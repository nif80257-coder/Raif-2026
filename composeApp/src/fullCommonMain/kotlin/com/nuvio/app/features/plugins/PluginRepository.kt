package com.nuvio.app.features.plugins

import co.touchlab.kermit.Logger
import com.nuvio.app.core.concurrent.runCatchingCancellable
import com.nuvio.app.core.i18n.localizedUiText
import com.nuvio.app.core.network.SupabaseProvider
import com.nuvio.app.features.addons.httpRequestRaw
import com.nuvio.app.features.profiles.ProfileRepository
import com.nuvio.app.features.tmdb.TmdbService
import com.nuvio.app.features.plugins.runtime.PluginRuntime
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.query.Order
import io.github.jan.supabase.postgrest.rpc
import kotlinx.atomicfu.atomic
import kotlinx.atomicfu.locks.SynchronizedObject
import kotlinx.atomicfu.locks.synchronized
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.put
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.plugins_error_enter_repo_url
import nuvio.composeapp.generated.resources.plugins_error_enter_valid_url
import nuvio.composeapp.generated.resources.plugins_error_provider_not_found
import nuvio.composeapp.generated.resources.plugins_manifest_no_providers
import nuvio.composeapp.generated.resources.plugins_repository_already_installed
import nuvio.composeapp.generated.resources.plugins_repository_install_failed
import nuvio.composeapp.generated.resources.plugins_repository_refresh_failed
import org.jetbrains.compose.resources.getString

@Serializable
private data class PluginRow(
    val url: String,
    val name: String? = null,
    val enabled: Boolean = true,
    @SerialName("sort_order") val sortOrder: Int = 0,
)

@Serializable
private data class PluginPushItem(
    val url: String,
    val name: String = "",
    val enabled: Boolean = true,
    @SerialName("sort_order") val sortOrder: Int = 0,
)

private data class PluginPersistenceSnapshot(
    val profileId: Int,
    val generation: Long,
    val revision: Long,
    val state: PluginsUiState,
)

private data class LoadedPluginState(
    val state: PluginsUiState,
    val requiresMigration: Boolean,
)

actual object PluginRepository {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val log = Logger.withTag("PluginRepository")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    /** How many refreshes in a row may fail before the scheduled refresh leaves the host alone. */
    private const val AutoRefreshFailureLimit = 3

    private val _uiState = MutableStateFlow(PluginsUiState())
    actual val uiState: StateFlow<PluginsUiState> = _uiState.asStateFlow()

    private var initialized = false
    private var currentProfileId = 1
    private val activeRefreshJobs = mutableMapOf<String, Job>()
    private var defaultSeedJob: Job? = null
    private val persistenceGeneration = atomic(0L)
    private val persistenceRevision = atomic(0L)
    private val persistenceLock = SynchronizedObject()
    private val persistedRevisionByProfile = mutableMapOf<Int, Long>()

    actual fun initialize() {
        val effectiveProfileId = resolveEffectiveProfileId(ProfileRepository.activeProfileId)
        val shouldRefreshStoredRepos = !initialized || currentProfileId != effectiveProfileId
        ensureStateLoadedForProfile(effectiveProfileId)
        seedDefaultRepositoriesIfNeeded(effectiveProfileId)
        if (!shouldRefreshStoredRepos) return

        val state = _uiState.value
        val nowEpochMs = currentEpochMillis()
        state.repositories.filter { repo ->
            shouldRefreshRepository(repo, state.scrapers, nowEpochMs)
        }.forEach { repo ->
            refreshRepositoryInternal(repo.manifestUrl, pushAfterRefresh = false, ensureInitialized = false)
        }
    }

    actual fun onProfileChanged(profileId: Int) {
        val effectiveProfileId = resolveEffectiveProfileId(profileId)
        if (effectiveProfileId == currentProfileId && initialized) return

        cancelActiveRefreshes()
        currentProfileId = effectiveProfileId
        initialized = false
        _uiState.value = PluginsUiState()
    }

    actual fun clearLocalState() {
        cancelActiveRefreshes()
        persistenceGeneration.incrementAndGet()
        currentProfileId = 1
        initialized = false
        _uiState.value = PluginsUiState()
    }

    actual suspend fun pullFromServer(profileId: Int) {
        val effectiveProfileId = resolveEffectiveProfileId(profileId)
        ensureStateLoadedForProfile(effectiveProfileId)
        runCatchingCancellable {
            val rows = SupabaseProvider.client.postgrest
                .from("plugins")
                .select {
                    filter { eq("profile_id", currentProfileId) }
                    order("sort_order", Order.ASCENDING)
                }
                .decodeList<PluginRow>()

            val serverUrls = dedupeManifestUrls(rows.map { it.url })
            val existingState = _uiState.value
            /*
             * A server copy written before the app bundled one more repository must not take it
             * away again: the local entry for a bundled default the server does not list is kept.
             */
            val keptDefaultUrls = existingState.repositories
                .map { repository -> repository.manifestUrl }
                .filter { url -> url in DefaultProviderRepositories && url !in serverUrls }
            val urls = serverUrls + keptDefaultUrls
            val existingReposByUrl = existingState.repositories.associateBy { it.manifestUrl }
            val nowEpochMs = currentEpochMillis()
            val nextRepos = urls.map { url ->
                val existing = existingReposByUrl[url]
                if (existing == null) {
                    PluginRepositoryItem(
                        manifestUrl = url,
                        name = url.substringBefore("?").substringAfterLast('/'),
                        isRefreshing = true,
                    )
                } else {
                    val shouldRefresh = shouldRefreshRepository(
                        repository = existing,
                        scrapers = existingState.scrapers,
                        nowEpochMs = nowEpochMs,
                    )
                    existing.copy(
                        isRefreshing = shouldRefresh,
                        errorMessage = if (shouldRefresh) null else existing.errorMessage,
                    )
                }
            }
            val nextScrapers = existingState.scrapers.filter { scraper ->
                urls.contains(scraper.repositoryUrl)
            }

            _uiState.value = PluginsUiState(
                pluginsEnabled = _uiState.value.pluginsEnabled,
                groupStreamsByRepository = _uiState.value.groupStreamsByRepository,
                repositories = nextRepos,
                scrapers = nextScrapers,
                defaultRepositoriesSeeded = _uiState.value.defaultRepositoriesSeeded,
                defaultRepositoriesSeededCount = _uiState.value.defaultRepositoriesSeededCount,
            )
            persist()

            nextRepos.filter(PluginRepositoryItem::isRefreshing).forEach { repository ->
                refreshRepository(repository.manifestUrl, pushAfterRefresh = false)
            }

            initialized = true
        }.onFailure { error ->
            log.e(error) { "pullFromServer failed" }
        }
    }

    actual suspend fun addRepository(rawUrl: String): AddPluginRepositoryResult {
        initialize()
        val manifestUrl = try {
            normalizeManifestUrl(rawUrl)
        } catch (error: IllegalArgumentException) {
            return AddPluginRepositoryResult.Error(error.message ?: getString(Res.string.plugins_error_enter_valid_url))
        }

        if (_uiState.value.repositories.any { it.manifestUrl == manifestUrl }) {
            return AddPluginRepositoryResult.Error(getString(Res.string.plugins_repository_already_installed))
        }

        return try {
            val previousById = _uiState.value.scrapers.associateBy { it.id }
            val (repo, scrapers) = fetchRepositoryData(
                manifestUrl = manifestUrl,
                previousScrapers = previousById,
            )
            _uiState.update { state ->
                state.copy(
                    repositories = state.repositories + repo,
                    scrapers = state.scrapers.filterNot { it.repositoryUrl == manifestUrl } + scrapers,
                )
            }
            persist()
            pushToServer()
            AddPluginRepositoryResult.Success(repo)
        } catch (error: Throwable) {
            AddPluginRepositoryResult.Error(error.message ?: getString(Res.string.plugins_repository_install_failed))
        }
    }

    actual fun removeRepository(manifestUrl: String) {
        initialize()
        _uiState.update { state ->
            state.copy(
                repositories = state.repositories.filterNot { it.manifestUrl == manifestUrl },
                scrapers = state.scrapers.filterNot { it.repositoryUrl == manifestUrl },
            )
        }
        persist()
        pushToServer()
    }

    actual fun refreshAll() {
        initialize()
        _uiState.value.repositories.forEach { repo ->
            refreshRepositoryInternal(repo.manifestUrl, pushAfterRefresh = false, ensureInitialized = false)
        }
    }

    actual fun refreshRepository(manifestUrl: String, pushAfterRefresh: Boolean) {
        refreshRepositoryInternal(manifestUrl, pushAfterRefresh, ensureInitialized = true)
    }

    private fun refreshRepositoryInternal(
        manifestUrl: String,
        pushAfterRefresh: Boolean,
        ensureInitialized: Boolean,
    ) {
        if (ensureInitialized) {
            initialize()
        }
        val existingJob = activeRefreshJobs[manifestUrl]
        if (existingJob?.isActive == true) return

        markRefreshing(manifestUrl)
        var refreshJob: Job? = null
        refreshJob = scope.launch {
            try {
                val result = runCatchingCancellable {
                    val previous = _uiState.value.scrapers.associateBy { it.id }
                    fetchRepositoryData(manifestUrl, previous)
                }

                _uiState.update { state ->
                    if (state.repositories.none { it.manifestUrl == manifestUrl }) return@update state
                    result.fold(
                        onSuccess = { (repo, scrapers) ->
                            val updatedRepos = state.repositories.map { existing ->
                                if (existing.manifestUrl == manifestUrl) {
                                    // A successful refresh is what puts a repository back on the
                                    // automatic schedule after it rested through failures.
                                    repo.copy(consecutiveRefreshFailures = 0)
                                } else {
                                    existing
                                }
                            }
                            state.copy(
                                repositories = updatedRepos,
                                scrapers = state.scrapers.filterNot { it.repositoryUrl == manifestUrl } + scrapers,
                            )
                        },
                        onFailure = { error ->
                            state.copy(
                                repositories = state.repositories.map { existing ->
                                    if (existing.manifestUrl == manifestUrl) {
                                        existing.copy(
                                            isRefreshing = false,
                                            consecutiveRefreshFailures = existing.consecutiveRefreshFailures + 1,
                                            errorMessage = error.message ?: localizedUiText(
                                                "Refresh failed.",
                                            ) { getString(Res.string.plugins_repository_refresh_failed) },
                                        )
                                    } else {
                                        existing
                                    }
                                },
                            )
                        },
                    )
                }
                persist()
                if (pushAfterRefresh) {
                    pushToServer()
                }
            } finally {
                if (activeRefreshJobs[manifestUrl] === refreshJob) {
                    activeRefreshJobs.remove(manifestUrl)
                }
            }
        }
        activeRefreshJobs[manifestUrl] = refreshJob
    }

    actual fun toggleScraper(scraperId: String, enabled: Boolean) {
        initialize()
        _uiState.update { state ->
            state.copy(
                scrapers = state.scrapers.map { scraper ->
                    if (scraper.id == scraperId) {
                        scraper.copy(enabled = if (scraper.manifestEnabled) enabled else false)
                    } else {
                        scraper
                    }
                },
            )
        }
        persist()
    }

    actual fun setPluginsEnabled(enabled: Boolean) {
        initialize()
        _uiState.update { it.copy(pluginsEnabled = enabled) }
        persist()
    }

    actual fun setGroupStreamsByRepository(enabled: Boolean) {
        initialize()
        _uiState.update { it.copy(groupStreamsByRepository = enabled) }
        persist()
    }

    actual fun setLocalPluginSearchPaused(paused: Boolean) {
        PluginRuntime.setSearchPaused(paused)
    }

    actual fun getEnabledScrapersForType(type: String): List<PluginScraper> {
        initialize()
        if (!_uiState.value.pluginsEnabled) return emptyList()
        return _uiState.value.scrapers.filter { scraper ->
            scraper.enabled && scraper.supportsType(type)
        }
    }

    actual suspend fun testScraper(scraperId: String): Result<List<PluginRuntimeResult>> {
        initialize()
        val scraper = _uiState.value.scrapers.find { it.id == scraperId }
            ?: return Result.failure(IllegalArgumentException(getString(Res.string.plugins_error_provider_not_found)))

        val mediaType = if (scraper.supportsType("movie")) "movie" else "tv"
        val season = if (mediaType == "tv") 1 else null
        val episode = if (mediaType == "tv") 1 else null
        return executeScraperInternal(
            scraper = scraper,
            tmdbId = "603",
            mediaType = mediaType,
            season = season,
            episode = episode,
            respectSearchPause = false,
        )
    }

    actual suspend fun executeScraper(
        scraper: PluginScraper,
        tmdbId: String,
        mediaType: String,
        season: Int?,
        episode: Int?,
        timeoutMs: Long,
    ): Result<List<PluginRuntimeResult>> = executeScraperInternal(
        scraper = scraper,
        tmdbId = tmdbId,
        mediaType = mediaType,
        season = season,
        episode = episode,
        respectSearchPause = true,
        timeoutMs = timeoutMs,
    )

    private suspend fun executeScraperInternal(
        scraper: PluginScraper,
        tmdbId: String,
        mediaType: String,
        season: Int?,
        episode: Int?,
        respectSearchPause: Boolean,
        timeoutMs: Long = DefaultPluginTimeoutMs,
    ): Result<List<PluginRuntimeResult>> {
        val resolvedTmdbId = resolvePluginTmdbId(
            tmdbId = tmdbId,
            mediaType = mediaType,
        )

        return runCatchingCancellable {
            PluginRuntime.executePlugin(
                code = scraper.code,
                tmdbId = resolvedTmdbId,
                mediaType = normalizePluginType(mediaType),
                season = season,
                episode = episode,
                scraperId = scraper.id,
                respectSearchPause = respectSearchPause,
                timeoutMs = timeoutMs,
            )
        }
    }

    private suspend fun resolvePluginTmdbId(
        tmdbId: String,
        mediaType: String,
    ): String {
        val trimmed = tmdbId.trim()
        if (trimmed.isBlank()) return tmdbId

        return TmdbService.ensureTmdbId(
            videoId = trimmed,
            mediaType = mediaType,
        ) ?: trimmed
    }

    /**
     * Fetches a repository manifest or one scraper's code.
     *
     * The host is a repository the user pasted, not one this app publishes, so it is reached through
     * the pinned transport: the address is checked at the moment the connection opens rather than
     * only before it. A manifest is JSON and a scraper is JavaScript, both far under the transport's
     * own ceiling, so the default bound is the one that applies.
     */
    private suspend fun fetchProviderText(url: String): String {
        val response = httpRequestRaw(
            method = "GET",
            url = url,
            headers = emptyMap(),
            body = "",
            proxied = true,
        )
        if (response.status !in 200..299) {
            throw IllegalStateException("Provider request failed with HTTP ${response.status}")
        }
        if (response.body.isBlank()) {
            throw IllegalStateException("Provider response was empty")
        }
        return response.body
    }

    private suspend fun fetchRepositoryData(
        manifestUrl: String,
        previousScrapers: Map<String, PluginScraper>,
    ): Pair<PluginRepositoryItem, List<PluginScraper>> {
        val storageProfileId = currentProfileId
        return withContext(Dispatchers.Default) {
            val payload = fetchProviderText(manifestUrl)
            val manifest = PluginManifestParser.parse(payload)
            val baseUrl = manifestUrl.substringBefore("?").removeSuffix("/manifest.json")

            val eligibleScrapers = manifest.scrapers
                .filter { scraper -> scraper.isSupportedOnCurrentPlatform() }
                .filterNot { scraper -> isExcludedProviderScraper(scraper.id) }
            val declaredScraperIds = eligibleScrapers.map { info -> "${manifestUrl.lowercase()}:${info.id}" }
            val refreshedScrapers = eligibleScrapers.mapNotNull { info ->
                val scraperId = "${manifestUrl.lowercase()}:${info.id}"
                val codeUrl = if (info.filename.startsWith("http://") || info.filename.startsWith("https://")) {
                    info.filename
                } else {
                    "$baseUrl/${info.filename.trimStart('/')}"
                }
                runCatchingCancellable {
                    val code = fetchProviderText(codeUrl)
                    val cached = PluginStorage.saveScraperCode(
                        profileId = storageProfileId,
                        scraperId = scraperId,
                        code = code,
                        overwrite = true,
                    )
                    if (!cached) {
                        log.w { "Failed to cache plugin scraper $scraperId" }
                    }
                    val previous = previousScrapers[scraperId]
                    val enabled = when {
                        !info.enabled -> false
                        previous != null -> previous.enabled
                        else -> info.enabled
                    }

                    PluginScraper(
                        id = scraperId,
                        repositoryUrl = manifestUrl,
                        name = info.name,
                        description = info.description.orEmpty(),
                        version = info.version,
                        filename = info.filename,
                        supportedTypes = info.supportedTypes,
                        enabled = enabled,
                        manifestEnabled = info.enabled,
                        hasSettings = info.hasSettings || code.contains("onSettings"),
                        logo = info.logo,
                        contentLanguage = info.contentLanguage ?: emptyList(),
                        formats = info.formats ?: info.supportedFormats,
                        code = code,
                    )
                }.onFailure {
                    // Keep serving the last cached code when one file fails during a repository refresh.
                    log.w { "Could not refresh plugin scraper ${info.id}; keeping its last available version" }
                }.getOrNull()
            }
            val scrapers = mergeRepositoryScrapers(
                repositoryUrl = manifestUrl,
                declaredScraperIds = declaredScraperIds,
                refreshedScrapers = refreshedScrapers,
                previousScrapers = previousScrapers.values.toList(),
            )

            // A repository whose every provider was dropped — anime only, or unavailable on iOS —
            // would be installed empty: it would take a row in settings, be refreshed for ever and
            // answer nothing. Refusing it here is what the user sees as "install failed", and it
            // also keeps the seeding walk from marking a dead list as offered.
            if (scrapers.isEmpty()) {
                throw IllegalArgumentException(getString(Res.string.plugins_manifest_no_providers))
            }

            val repo = PluginRepositoryItem(
                manifestUrl = manifestUrl,
                name = manifest.name,
                description = manifest.description,
                version = manifest.version,
                // Keep the manifest's eligible count so a provider with no previous code is retried
                // on the next initialization instead of disappearing until the next six-hour refresh.
                scraperCount = declaredScraperIds.size,
                lastUpdated = currentEpochMillis(),
                isRefreshing = false,
                errorMessage = null,
            )
            repo to scrapers
        }
    }

    private fun PluginManifestScraper.isSupportedOnCurrentPlatform(): Boolean {
        val platform = currentPluginPlatform().lowercase()
        val supported = supportedPlatforms?.map { it.lowercase() }?.toSet().orEmpty()
        val disabled = disabledPlatforms?.map { it.lowercase() }?.toSet().orEmpty()
        if (supported.isNotEmpty() && platform !in supported) return false
        if (platform in disabled) return false
        return true
    }

    private fun shouldRefreshRepository(
        repository: PluginRepositoryItem,
        scrapers: List<PluginScraper>,
        nowEpochMs: Long,
    ): Boolean =
        // A dead host is not asked again on a timer: three consecutive failures rest the scheduled
        // refresh, while a manual refresh from settings still goes through and can wake it.
        repository.consecutiveRefreshFailures < AutoRefreshFailureLimit &&
            (isPluginRepositoryRefreshDue(repository.lastUpdated, nowEpochMs) ||
                scrapers.count { scraper -> scraper.repositoryUrl == repository.manifestUrl } < repository.scraperCount)

    private fun markRefreshing(manifestUrl: String) {
        _uiState.update { state ->
            state.copy(
                repositories = state.repositories.map { repo ->
                    if (repo.manifestUrl == manifestUrl) {
                        repo.copy(isRefreshing = true, errorMessage = null)
                    } else {
                        repo
                    }
                },
            )
        }
    }

    /**
     * Installs the bundled provider repositories, so the source list works out of the box.
     *
     * [DefaultProviderRepositories] is walked as a prefix: the first runs install everything, and a
     * later version that bundles one more repository installs only the new entry, because the count
     * of entries already offered is stored with the profile. A profile that added repositories of
     * its own is left alone.
     */
    private fun seedDefaultRepositoriesIfNeeded(profileId: Int) {
        val state = _uiState.value
        val seededCount = state.defaultRepositoriesSeededCount.coerceIn(0, DefaultProviderRepositories.size)
        val pendingDefaults = DefaultProviderRepositories.drop(seededCount)

        if (pendingDefaults.isEmpty()) {
            if (!state.defaultRepositoriesSeeded) {
                _uiState.update { it.copy(defaultRepositoriesSeeded = true) }
                persist()
            }
            return
        }
        if (defaultSeedJob?.isActive == true) return

        val existingUrls = state.repositories.map { it.manifestUrl }
        if (existingUrls.any { url -> url !in DefaultProviderRepositories }) {
            // The profile curated its own repositories, so the bundle stays out of its way.
            _uiState.update {
                it.copy(
                    defaultRepositoriesSeeded = true,
                    defaultRepositoriesSeededCount = DefaultProviderRepositories.size,
                )
            }
            persist()
            return
        }

        var seedJob: Job? = null
        seedJob = scope.launch {
            pendingDefaults.forEach { manifestUrl ->
                if (currentProfileId != profileId) return@launch
                if (_uiState.value.repositories.any { it.manifestUrl == manifestUrl }) return@forEach

                val result = runCatchingCancellable {
                    fetchRepositoryData(manifestUrl, _uiState.value.scrapers.associateBy { it.id })
                }.getOrNull() ?: return@forEach

                _uiState.update { current ->
                    current.copy(
                        repositories = current.repositories + result.first,
                        scrapers = current.scrapers + result.second,
                    )
                }
            }

            val installedUrls = _uiState.value.repositories.map { it.manifestUrl }
            if (installedUrls.isEmpty()) {
                log.w { "seedDefaultRepositoriesIfNeeded() — nothing installed; retrying on the next launch" }
                return@launch
            }

            // Only the leading defaults that are actually in place count as offered, so a network
            // failure on one of them is retried on the next launch instead of being skipped.
            var offeredCount = 0
            while (offeredCount < DefaultProviderRepositories.size &&
                DefaultProviderRepositories[offeredCount] in installedUrls
            ) {
                offeredCount += 1
            }
            val complete = offeredCount == DefaultProviderRepositories.size
            if (!complete) {
                log.w { "seedDefaultRepositoriesIfNeeded() — defaults incomplete; retrying on the next launch" }
            }
            _uiState.update {
                it.copy(
                    defaultRepositoriesSeeded = complete,
                    defaultRepositoriesSeededCount = offeredCount,
                )
            }
            persist()
            pushToServer()
            log.i { "seedDefaultRepositoriesIfNeeded() — default repositories in place: $complete" }
        }
        defaultSeedJob = seedJob
    }

    private fun pushToServer() {
        scope.launch {
            runCatchingCancellable {
                val repos = _uiState.value.repositories.mapIndexed { index, repo ->
                    PluginPushItem(
                        url = repo.manifestUrl,
                        name = repo.name,
                        enabled = true,
                        sortOrder = index,
                    )
                }

                val params = buildJsonObject {
                    put("p_profile_id", currentProfileId)
                    put("p_plugins", json.encodeToJsonElement(repos))
                }
                SupabaseProvider.client.postgrest.rpc("sync_push_plugins", params)
            }.onFailure { error ->
                log.e(error) { "pushToServer failed" }
            }
        }
    }

    private fun persist() {
        val snapshot = PluginPersistenceSnapshot(
            profileId = currentProfileId,
            generation = persistenceGeneration.value,
            revision = persistenceRevision.incrementAndGet(),
            state = _uiState.value,
        )
        val requiresCodeWrite = snapshot.state.scrapers.any { scraper ->
            !PluginStorage.hasScraperCode(snapshot.profileId, scraper.id)
        }
        if (requiresCodeWrite) {
            scope.launch { persist(snapshot) }
        } else {
            persist(snapshot)
        }
    }

    private fun persist(snapshot: PluginPersistenceSnapshot) {
        if (snapshot.generation != persistenceGeneration.value) return
        var cached = true
        snapshot.state.scrapers.forEach { scraper ->
            val scraperCached = PluginStorage.saveScraperCode(
                profileId = snapshot.profileId,
                scraperId = scraper.id,
                code = scraper.code,
                overwrite = false,
            )
            cached = scraperCached && cached
        }
        if (!cached || snapshot.generation != persistenceGeneration.value) {
            if (!cached) {
                log.w { "Failed to persist plugin scraper cache for profile ${snapshot.profileId}" }
            }
            return
        }

        synchronized(persistenceLock) {
            if (snapshot.generation != persistenceGeneration.value) return@synchronized
            val persistedRevision = persistedRevisionByProfile[snapshot.profileId] ?: Long.MIN_VALUE
            if (snapshot.revision < persistedRevision) return@synchronized
            val payload = snapshot.state.toStoredPluginsState()
            PluginStorage.saveState(snapshot.profileId, json.encodeToString(payload))
            if (snapshot.state.scrapers.isNotEmpty()) {
                // The installed providers are the authority on which failure record is still worth
                // keeping: a repository the viewer removed leaves its providers behind otherwise.
                PluginScraperHealth.pruneToInstalled(
                    profileId = snapshot.profileId,
                    installedScraperIds = snapshot.state.scrapers.mapTo(mutableSetOf()) { it.id },
                )
            }
            persistedRevisionByProfile[snapshot.profileId] = snapshot.revision
        }
    }

    private fun loadStoredState(profileId: Int): StoredPluginsState? {
        val raw = PluginStorage.loadState(profileId)?.trim().orEmpty()
        if (raw.isBlank()) return null
        return runCatchingCancellable {
            json.decodeFromString<StoredPluginsState>(raw)
        }.getOrNull()
    }

    private fun cancelActiveRefreshes() {
        activeRefreshJobs.values.forEach(Job::cancel)
        activeRefreshJobs.clear()
    }

    private fun ensureStateLoadedForProfile(profileId: Int) {
        if (initialized && currentProfileId == profileId) return

        if (currentProfileId != profileId) {
            cancelActiveRefreshes()
        }

        currentProfileId = profileId
        val loadedState = loadStateAsUiState(profileId)
        _uiState.value = loadedState.state
        initialized = true
        if (loadedState.requiresMigration) persist()
    }

    private fun loadStateAsUiState(profileId: Int): LoadedPluginState {
        val stored = loadStoredState(profileId)
        var requiresMigration = false
        val scrapers = stored?.scrapers
            ?.mapNotNull { storedScraper ->
                storedScraper.restorePluginScraper { scraperId ->
                    PluginStorage.loadScraperCode(profileId, scraperId)
                }?.also { restored ->
                    requiresMigration = requiresMigration || restored.requiresMigration
                }?.scraper
            }
            ?: emptyList()
        return LoadedPluginState(
            state = PluginsUiState(
                pluginsEnabled = stored?.pluginsEnabled ?: true,
                groupStreamsByRepository = stored?.groupStreamsByRepository ?: false,
                repositories = stored?.repositories
                    ?.map {
                        PluginRepositoryItem(
                            manifestUrl = it.manifestUrl,
                            name = it.name,
                            description = it.description,
                            version = it.version,
                            scraperCount = it.scraperCount,
                            lastUpdated = it.lastUpdated,
                            consecutiveRefreshFailures = it.consecutiveRefreshFailures,
                            isRefreshing = false,
                            errorMessage = null,
                        )
                    }
                    ?: emptyList(),
                scrapers = scrapers,
                defaultRepositoriesSeeded = stored?.defaultRepositoriesSeeded ?: false,
                defaultRepositoriesSeededCount = stored?.defaultRepositoriesSeededCount ?: 0,
            ),
            requiresMigration = requiresMigration,
        )
    }

    private fun dedupeManifestUrls(urls: List<String>): List<String> =
        urls.map(::ensureManifestSuffix).distinct()

    private fun ensureManifestSuffix(url: String): String {
        val path = url.substringBefore("?").trimEnd('/')
        val query = url.substringAfter("?", "")
        val withSuffix = if (path.endsWith("/manifest.json")) path else "$path/manifest.json"
        return if (query.isEmpty()) withSuffix else "$withSuffix?$query"
    }

    private fun normalizeManifestUrl(rawUrl: String): String {
        val trimmed = rawUrl.trim()
        // `require`'s message is read on the thread that found the problem, and the resources call
        // behind it suspends: the English sentence is returned at once and the translation lands in
        // the shared map, exactly as the rest of the published text does.
        require(trimmed.isNotEmpty()) {
            localizedUiText("Enter a repository URL.") { getString(Res.string.plugins_error_enter_repo_url) }
        }

        val normalizedScheme = when {
            trimmed.startsWith("http://") || trimmed.startsWith("https://") -> trimmed
            else -> "https://$trimmed"
        }

        val withoutFragment = normalizedScheme.substringBefore("#")
        val query = withoutFragment.substringAfter("?", "")
        val path = withoutFragment.substringBefore("?").trimEnd('/')
        val manifestPath = if (path.endsWith("/manifest.json")) path else "$path/manifest.json"
        return if (query.isEmpty()) manifestPath else "$manifestPath?$query"
    }

    private fun resolveEffectiveProfileId(profileId: Int): Int {
        val active = ProfileRepository.state.value.activeProfile
        return if (active != null && !active.id.isBlank() && active.usesPrimaryPlugins) 1 else profileId
    }
}
