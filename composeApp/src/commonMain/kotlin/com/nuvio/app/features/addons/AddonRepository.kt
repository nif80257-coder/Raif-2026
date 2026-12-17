package com.nuvio.app.features.addons

import co.touchlab.kermit.Logger
import com.nuvio.app.core.auth.AuthRepository
import com.nuvio.app.core.auth.AuthState
import com.nuvio.app.core.auth.isCurrentSupabaseAccount
import com.nuvio.app.core.auth.requireSupabaseAccountUserId
import com.nuvio.app.core.network.SupabaseProvider
import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
import com.nuvio.app.features.home.HomeCatalogSettingsRepository
import com.nuvio.app.features.profiles.ProfileRepository
import io.github.jan.supabase.postgrest.postgrest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import com.nuvio.app.core.i18n.localizedUiText
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import nuvio.composeapp.generated.resources.*
import com.nuvio.app.core.i18n.localizedUiText
import org.jetbrains.compose.resources.getString

private typealias AddonRow = UserAddonSyncRecord

@Serializable
private data class AddonWriteRow(
    @SerialName("user_id") val userId: String,
    @SerialName("addon_id") val addonId: String,
    @SerialName("manifest_url") val manifestUrl: String,
    val name: String? = null,
    val enabled: Boolean = true,
    val config: JsonObject = JsonObject(emptyMap()),
)

private const val ADDON_PUSH_DEBOUNCE_MS = 500L

/** A cold start spreads its manifest refreshes out from the staggered queue. */
private const val MANIFEST_REFRESH_STAGGER_MS = 150L
private const val MAX_MANIFEST_STAGGER_SLOTS = 40

object AddonRepository {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val log = Logger.withTag("AddonRepository")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val _uiState = MutableStateFlow(AddonsUiState())
    val uiState: StateFlow<AddonsUiState> = _uiState.asStateFlow()

    private var initialized = false
    private var currentProfileId: Int = 1
    private var liveSyncJob: Job? = null
    private val activeRefreshJobs = mutableMapOf<String, Job>()
    private var defaultAddonSeedJob: Job? = null
    private val pushJobsByProfile = mutableMapOf<Int, Job>()

    /**
     * A cold start resolves every installed add-on, and the shipped list has twenty-six.
     * Four at a time keeps the launch from opening every connection at once; the rest queue
     * behind and fill in as they answer, and a paused source skips the queue entirely.
     */
    private val manifestRefreshSemaphore = Semaphore(4)

    /**
     * Marks that the retired bundled sources were already removed from this profile.
     *
     * The value is versioned because the list of retired sources changes as the bundle is
     * re-checked: bumping it makes the prune run once more, which is how a profile that was
     * seeded with a debrid-dependent source loses it.
     */
    private const val RETIRED_DEFAULTS_CACHE = "retired-default-addons-v3"

    fun initialize() {
        val effectiveProfileId = resolveEffectiveProfileId(ProfileRepository.activeProfileId)
        if (initialized) return
        initialized = true
        currentProfileId = effectiveProfileId
        log.d { "initialize() — loading local addons for profile $currentProfileId" }

        pruneRetiredDefaultAddons(currentProfileId)

        val rawStoredUrls = dedupeManifestUrls(AddonStorage.loadInstalledAddonUrls(currentProfileId))
        val cachedBeforeMigration = CachedManifestStore.load(currentProfileId)
        val rawEnabledStates = AddonStorage.loadAddonEnabledStates(currentProfileId)
        val migratedUrls = linkedMapOf<String, String>()
        rawStoredUrls.forEach { rawUrl ->
            val normalized = runCatching { normalizeAddonManifestUrl(rawUrl) }.getOrNull()
                ?: return@forEach
            val cachedManifest = cachedBeforeMigration[rawUrl]?.manifest
                ?: cachedBeforeMigration[normalized]?.manifest
            val split = splitSecretAddonConfigUrl(normalized, cachedManifest?.configFields.orEmpty())
            var persistedUrl = split.safeManifestUrl
            if (split.secretQueryPairs.isNotEmpty() || split.secretPath != null) {
                val saved = runCatching {
                    AddonConfigSecretStore.storeSecretQueryPairs(
                        profileId = currentProfileId,
                        safeManifestUrl = split.safeManifestUrl,
                        queryPairs = split.secretQueryPairs,
                        secretPath = split.secretPath,
                    )
                }.getOrDefault(false)
                if (!saved) {
                    // Keep the working legacy URL until protected storage is available; the next
                    // launch will retry the migration instead of silently breaking this source.
                    persistedUrl = normalized
                    log.w { "A legacy add-on credential could not be migrated to secure storage" }
                }
            }
            if (isSafePublicWebUrl(persistedUrl)) {
                migratedUrls[rawUrl] = persistedUrl
            }
        }
        val storedUrls = migratedUrls.values.distinct()
        val enabledByUrl = migratedUrls.entries.associate { (oldUrl, safeUrl) ->
            safeUrl to (rawEnabledStates[oldUrl] ?: rawEnabledStates[safeUrl] ?: true)
        }
        if (storedUrls != rawStoredUrls) {
            AddonStorage.saveInstalledAddonUrls(currentProfileId, storedUrls)
            AddonStorage.saveAddonEnabledStates(currentProfileId, enabledByUrl)
            CachedManifestStore.rekey(currentProfileId, migratedUrls)
        }
        log.d { "initialize() — local addon count: ${storedUrls.size}" }
        if (storedUrls.isEmpty()) {
            seedDefaultAddonsIfNeeded(currentProfileId)
            // The loop must run even with nothing installed yet: the seeded sources appear in
            // state only after their manifests arrive, and a loop started now is what keeps
            // re-asking them once they exist.
            startLiveSync()
            return
        }
        // Top up anything the first attempt could not fetch (a launch made while offline, say).
        seedDefaultAddonsIfNeeded(currentProfileId)

        // Catalogs come from the manifests kept by the last launch, so the home screen has
        // something to draw before the first response arrives. Anything stale is re-fetched in
        // the background, staggered, instead of sixty sockets opening at once.
        val cachedByUrl = CachedManifestStore.load(currentProfileId)
        val storedNames = AddonCustomNames.load(currentProfileId)
        val existingByUrl = _uiState.value.addons.associateBy(ManagedAddon::manifestUrl)
        _uiState.value = AddonsUiState(
            addons = storedUrls.map { manifestUrl ->
                existingByUrl[manifestUrl].toRestoredAddon(
                    manifestUrl = manifestUrl,
                    cached = cachedByUrl[manifestUrl],
                    userSetName = storedNames[manifestUrl],
                    enabled = enabledByUrl[manifestUrl],
                )
            },
        )

        val addonsByUrl = _uiState.value.addons.associateBy(ManagedAddon::manifestUrl)
        // A paused source is not asked again at startup: its cached manifest still draws its
        // shelves, and the pause exists precisely so a slow host stops costing launch time.
        val pausedManifestUrls = AddonFailureMemory.pausedManifestUrls()
        storedUrls.forEachIndexed { index, manifestUrl ->
            val addon = addonsByUrl[manifestUrl]
            if (addon?.enabled != true) return@forEachIndexed
            if (manifestUrl in pausedManifestUrls) return@forEachIndexed
            if (cachedByUrl[manifestUrl]?.isFresh == true) return@forEachIndexed
            refreshAddon(
                manifestUrl = manifestUrl,
                staggerIndex = index,
                showProgress = addon.manifest == null,
            )
        }
        CachedManifestStore.retainOnly(currentProfileId, storedUrls.toSet())

        // Paused sources are skipped above; this is the once-a-day way back for a host that
        // recovered, without making every launch pay for it.
        scope.launch { recheckPausedSources(currentProfileId) }
        startLiveSync()
    }

    /**
     * Re-fetches every enabled manifest on a short cadence while the app runs, so an edit on a
     * source (a new catalog, a renamed source, a changed link) lands here without a relaunch.
     * Each refresh replaces the manifest in state, which is what the home, search and add-ons
     * screens already rebuild their shelves from.
     */
    private fun startLiveSync() {
        liveSyncJob?.cancel()
        val profileId = currentProfileId
        liveSyncJob = scope.launch {
            while (true) {
                delay(ManifestLiveSyncIntervalMs)
                if (currentProfileId != profileId) return@launch
                syncManifestsIfDue(profileId)
            }
        }
    }

    /**
     * One live-sync pass: refreshes every enabled, non-paused manifest and records the pass time.
     * Out of sync runs it fires on a foreground return once the interval has passed, which is the
     * moment a viewer who left the app open overnight still sees the source's edits.
     */
    fun syncManifestsIfDue(profileId: Int = currentProfileId) {
        if (!initialized || profileId != currentProfileId) return
        val enabled = _uiState.value.addons.filter { it.enabled }
        val nowMs = EpisodeReleaseDatePlatform.nowEpochMs()
        val lastSyncAtMs = AddonStorage.loadStartupCache(profileId, ADDON_LIVE_SYNC_CACHE)
            ?.toLongOrNull() ?: 0L
        if (!shouldLiveSyncAddons(nowMs, lastSyncAtMs, enabled.size)) return
        AddonStorage.saveStartupCache(profileId, ADDON_LIVE_SYNC_CACHE, nowMs.toString())
        val paused = AddonFailureMemory.pausedManifestUrls()
        enabled
            .distinctBy { it.manifestUrl }
            .filterNot { it.manifestUrl in paused }
            .forEachIndexed { index, addon ->
                refreshAddon(
                    manifestUrl = addon.manifestUrl,
                    forceRefresh = true,
                    staggerIndex = index,
                    showProgress = addon.manifest == null,
                )
            }
    }

    /**
     * Removes the bundled sources that were dropped from the shipped list from a profile that
     * still has them, once. A profile seeded before the list was checked keeps its own added
     * sources; only the exact retired hosts go.
     */
    private fun pruneRetiredDefaultAddons(profileId: Int) {
        if (AddonStorage.loadStartupCache(profileId, RETIRED_DEFAULTS_CACHE) != null) return
        val storedUrls = AddonStorage.loadInstalledAddonUrls(profileId)
        if (storedUrls.isNotEmpty()) {
            val kept = storedUrls.filterNot(::isRetiredDefaultAddon)
            if (kept.size != storedUrls.size) {
                log.i { "Pruning ${storedUrls.size - kept.size} retired bundled add-ons" }
                AddonStorage.saveInstalledAddonUrls(profileId, kept)
            }
        }
        AddonStorage.saveStartupCache(profileId, RETIRED_DEFAULTS_CACHE, "1")
    }

    fun onProfileChanged(profileId: Int) {
        val effectiveProfileId = resolveEffectiveProfileId(profileId)
        if (effectiveProfileId == currentProfileId && initialized) return
        cancelActiveRefreshes()
        liveSyncJob?.cancel()
        liveSyncJob = null
        currentProfileId = effectiveProfileId
        initialized = false
        _uiState.value = AddonsUiState()
    }

    fun clearLocalState() {
        cancelActiveRefreshes()
        liveSyncJob?.cancel()
        liveSyncJob = null
        pushJobsByProfile.values.forEach(Job::cancel)
        pushJobsByProfile.clear()
        currentProfileId = 1
        initialized = false
        _uiState.value = AddonsUiState()
    }

    suspend fun pullFromServer(profileId: Int) {
        currentProfileId = resolveEffectiveProfileId(profileId)
        val syncProfileId = currentProfileId
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        if (authState.isAnonymous) return
        val userId = authState.userId
        log.i { "pullFromServer() — profileId=$syncProfileId, initialized=$initialized" }
        try {
            val rows = SupabaseProvider.client.postgrest
                .from("user_addons")
                .select { filter { eq("user_id", userId) } }
                .decodeList<AddonRow>()
            if (!isCurrentSupabaseAccount(userId) || currentProfileId != syncProfileId) return

            val rowsByUrl = linkedMapOf<String, AddonRow>()
            rows.mapNotNull(::sanitizeUserAddonSyncRecord)
                .sortedBy { row -> safeAddonSortOrder(row.config) }
                .forEach { row ->
                    if (!rowsByUrl.containsKey(row.manifestUrl)) {
                        rowsByUrl[row.manifestUrl] = row
                    }
                }

            val queued = AccountUserAddonSyncOutbox.pendingFor(userId, syncProfileId)
            val pendingIds = queued?.mutations.orEmpty().mapTo(mutableSetOf()) { it.addonId }
            val storedUrls = dedupeManifestUrls(AddonStorage.loadInstalledAddonUrls(syncProfileId))
            val enabledByUrl = AddonStorage.loadAddonEnabledStates(syncProfileId)
                .mapKeys { (url, _) -> ensureManifestSuffix(url) }
            val currentByUrl = _uiState.value.addons.associateBy(ManagedAddon::manifestUrl)
            val localOnly = storedUrls.mapIndexedNotNull { index, url ->
                val addon = currentByUrl[url]
                val addonId = AddonConfigSecretStore.safeRemoteManifestUrl(
                    url,
                    addon?.manifest?.configFields.orEmpty(),
                ) ?: return@mapIndexedNotNull null
                if (addonId in rowsByUrl || addonId in pendingIds) return@mapIndexedNotNull null
                PendingUserAddonMutation(
                    addonId = addonId,
                    manifestUrl = addonId,
                    name = addon?.userSetName?.takeIf(String::isNotBlank)
                        ?: addon?.manifest?.name?.takeIf(String::isNotBlank),
                    enabled = enabledByUrl[url] ?: addon?.enabled ?: true,
                    config = JsonObject(mapOf("sort_order" to JsonPrimitive(rowsByUrl.size + index))),
                )
            }
            if (localOnly.isNotEmpty()) {
                AccountUserAddonSyncOutbox.record(
                    PendingUserAddonChange(userId, syncProfileId, localOnly),
                )
            }

            val pending = AccountUserAddonSyncOutbox.pendingFor(userId, syncProfileId)
            val mergedRows = applyPendingUserAddonMutations(rowsByUrl.values.toList(), pending?.mutations.orEmpty())
                .withIndex()
                .sortedWith(
                    compareBy<IndexedValue<UserAddonSyncRecord>> {
                        it.value.config["sort_order"]?.jsonPrimitive?.intOrNull ?: Int.MAX_VALUE
                    }.thenBy { it.index },
                )
                .map { it.value }
                // The server row list can still carry sources that were dropped from the shipped
                // list, because it was synced before the list was checked. Pruning on launch is
                // not enough: the next pull would restore them.
                .filterNot { row -> isRetiredDefaultAddon(row.manifestUrl) }
            if (mergedRows.isEmpty() && storedUrls.isNotEmpty()) {
                // A server copy that held nothing but retired sources must not leave the profile
                // with no sources at all: the device list already installed stays in place.
                log.w { "pullFromServer() — server list held only retired sources; keeping the local list" }
                return
            }
            val urls = mergedRows.map { row -> ensureManifestSuffix(row.manifestUrl) }
            log.i { "pullFromServer() — server returned ${rows.size} addons; merged ${urls.size}" }
            val cachedByUrl = CachedManifestStore.load(syncProfileId)
            _uiState.value = AddonsUiState(
                addons = mergedRows.map { row ->
                    val url = ensureManifestSuffix(row.manifestUrl)
                    currentByUrl[url].toRestoredAddon(
                        manifestUrl = url,
                        cached = cachedByUrl[url],
                        userSetName = row.name?.takeIf(String::isNotBlank),
                        enabled = row.enabled,
                    )
                },
            )
            persist()
            urls.forEach { url ->
                val existing = currentByUrl[url]
                val addon = _uiState.value.addons.firstOrNull { it.manifestUrl == url }
                if (addon?.enabled == true && (existing == null || (addon.manifest == null && !addon.isRefreshing))) {
                    refreshAddon(url)
                }
            }
            flushPendingToServer(userId, syncProfileId)
            if (currentProfileId != syncProfileId || !isCurrentSupabaseAccount(userId)) return
            initialized = true
            log.i { "pullFromServer() — applied ${urls.size} addons to state" }
        } catch (error: CancellationException) {
            throw error
        } catch (error: Throwable) {
            if (AuthRepository.signOutIfSessionInvalid(error, "Addon pull")) return
            log.e(error) { "pullFromServer() — FAILED" }
        }
    }

    suspend fun awaitManifestsLoaded() {
        if (_uiState.value.addons.isEmpty()) return
        uiState.first { state ->
            state.addons.isEmpty() ||
                state.addons.any { it.manifest != null } ||
                state.addons.none { it.isRefreshing }
        }
    }

    suspend fun addAddon(
        rawUrl: String,
        configFields: List<AddonConfigField> = emptyList(),
        replacingManifestUrl: String? = null,
    ): AddAddonResult {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) {
            return AddAddonResult.Error(getString(Res.string.profile_primary_addons_required))
        }
        log.i { "addAddon() — validating manifest URL" }
        val manifestUrl = runCatching { normalizeAddonManifestUrl(rawUrl) }.getOrNull()
            ?: return AddAddonResult.Error(getString(Res.string.addon_invalid_url))
        val split = splitSecretAddonConfigUrl(manifestUrl, configFields)
        val safeManifestUrl = split.safeManifestUrl
        val hasSecrets = split.secretQueryPairs.isNotEmpty() || split.secretPath != null
        if (hasSecrets && !manifestUrl.startsWith("https://", ignoreCase = true)) {
            return AddAddonResult.Error(getString(Res.string.addons_config_secret_https_required))
        }

        val existingAddon = _uiState.value.addons.firstOrNull { it.manifestUrl == safeManifestUrl }
        if (existingAddon != null && replacingManifestUrl != safeManifestUrl) {
            return AddAddonResult.Error(getString(Res.string.addon_already_installed))
        }

        val manifest = try {
            withContext(Dispatchers.Default) {
                val payload = fetchAddonResponseText(manifestUrl)
                val parsed = AddonManifestParser.parse(
                    manifestUrl = safeManifestUrl,
                    payload = payload,
                )
                if (hasSecrets && !AddonConfigSecretStore.storeSecretQueryPairs(
                        profileId = currentProfileId,
                        safeManifestUrl = safeManifestUrl,
                        queryPairs = split.secretQueryPairs,
                        secretPath = split.secretPath,
                    )
                ) {
                    throw AddonSecretStorageUnavailableException()
                }
                CachedManifestStore.save(
                    profileId = currentProfileId,
                    manifestUrl = safeManifestUrl,
                    payload = payload,
                )
                parsed
            }
        } catch (error: Throwable) {
            if (error is CancellationException) throw error
            if (error is AddonSecretStorageUnavailableException) {
                return AddAddonResult.Error(getString(Res.string.addons_config_secret_storage_unavailable))
            }
            // Transport exceptions may include the full URL, so the screen is given a sentence that
            // says which part failed — an address that does not resolve, a server that answered
            // with a status, or one that stayed silent — instead of one sentence for all three.
            log.w { "addAddon() — the manifest did not load" }
            return AddAddonResult.Error(error.addonInstallFailureMessage())
        }

        if (existingAddon != null) {
            _uiState.update { current ->
                current.copy(addons = current.addons.map { addon ->
                    if (addon.manifestUrl == safeManifestUrl) {
                        addon.copy(manifest = manifest, isRefreshing = false, errorMessage = null)
                    } else {
                        addon
                    }
                })
            }
            return AddAddonResult.Success(manifest)
        }

        _uiState.update { current ->
            current.copy(
                addons = current.addons + ManagedAddon(
                    manifestUrl = safeManifestUrl,
                    manifest = manifest,
                    isRefreshing = false,
                    errorMessage = null,
                ),
            )
        }
        persist()
        queueAddonChanges(changedManifestUrls = setOf(safeManifestUrl))
        pushToServer()
        return AddAddonResult.Success(manifest)
    }

    /** The sentence the screen shows for a manifest that could not be read, by what failed. */
    private suspend fun Throwable.addonInstallFailureMessage(): String = when {
        this is AddonHttpStatusException -> getString(Res.string.addon_install_failed_http, statusCode)
        this is AddonUnsafeDestinationException -> getString(Res.string.addon_install_failed_not_found)
        isTimeoutFailure(this) -> getString(Res.string.addon_install_failed_timeout)
        else -> getString(Res.string.addon_source_unreachable)
    }

    /**
     * Saves new settings onto an installed source instead of adding a second copy.
     *
     * The configured manifest URL replaces the current one in the same position, keeping the
     * source's name and enabled state, so a token or a filter can be changed from the app without
     * the list growing a near-identical twin.
     */
    suspend fun replaceAddon(
        currentManifestUrl: String,
        rawNewUrl: String,
        configFields: List<AddonConfigField> = emptyList(),
    ): AddAddonResult {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) {
            return AddAddonResult.Error(getString(Res.string.profile_primary_addons_required))
        }
        val before = _uiState.value.addons
        val oldIndex = before.indexOfFirst { addon -> addon.manifestUrl == currentManifestUrl }
        val oldAddon = before.getOrNull(oldIndex) ?: return addAddon(rawNewUrl, configFields)

        val added = addAddon(
            rawUrl = rawNewUrl,
            configFields = configFields,
            replacingManifestUrl = currentManifestUrl,
        )
        if (added !is AddAddonResult.Success) return added
        val newUrl = added.manifest.transportUrl
        if (newUrl == currentManifestUrl) return added

        _uiState.update { current ->
            val withoutOld = current.addons.filterNot { addon ->
                addon.manifestUrl == currentManifestUrl
            }
            val editedAddon = withoutOld.firstOrNull { addon -> addon.manifestUrl == newUrl }
                ?: return@update current
            val edited = editedAddon.copy(
                userSetName = editedAddon.userSetName ?: oldAddon.userSetName,
                enabled = oldAddon.enabled,
            )
            val others = withoutOld.filterNot { addon -> addon.manifestUrl == newUrl }
            val insertAt = oldIndex.coerceIn(0, others.size)
            current.copy(addons = others.toMutableList().apply { add(insertAt, edited) })
        }
        CachedManifestStore.remove(currentProfileId, currentManifestUrl)
        AddonConfigSecretStore.remove(currentProfileId, currentManifestUrl)
        persist()
        queueAddonChanges(
            changedManifestUrls = setOf(newUrl),
            deletedManifestUrls = setOf(currentManifestUrl),
        )
        pushToServer()
        return added
    }

    fun removeAddon(manifestUrl: String) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        log.i { "removeAddon() — removing installed add-on" }
        var changed = false
        _uiState.update { current ->
            val updatedAddons = current.addons.filterNot { it.manifestUrl == manifestUrl }
            changed = updatedAddons.size != current.addons.size
            if (changed) current.copy(addons = updatedAddons) else current
        }
        if (!changed) return
        CachedManifestStore.remove(currentProfileId, manifestUrl)
        AddonConfigSecretStore.remove(currentProfileId, manifestUrl)
        persist()
        queueAddonChanges(deletedManifestUrls = setOf(manifestUrl))
        pushToServer()
    }

    fun moveAddon(fromIndex: Int, toIndex: Int) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        var changed = false
        _uiState.update { current ->
            val addons = current.addons
            if (
                fromIndex !in addons.indices ||
                toIndex !in addons.indices ||
                fromIndex == toIndex
            ) {
                return@update current
            }

            val reordered = addons.toMutableList()
            val movingAddon = reordered.removeAt(fromIndex)
            reordered.add(toIndex, movingAddon)
            changed = true
            current.copy(addons = reordered)
        }
        if (!changed) return
        persist()
        queueAddonChanges(changedManifestUrls = _uiState.value.addons.mapTo(mutableSetOf(), ManagedAddon::manifestUrl))
        pushToServer()
    }

    fun setAddonEnabled(manifestUrl: String, enabled: Boolean) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        var shouldRefresh = false
        var changed = false
        _uiState.update { current ->
            current.copy(
                addons = current.addons.map { addon ->
                    if (addon.manifestUrl != manifestUrl || addon.enabled == enabled) {
                        addon
                    } else {
                        changed = true
                        shouldRefresh = enabled && addon.manifest == null && !addon.isRefreshing
                        addon.copy(enabled = enabled)
                    }
                },
            )
        }
        if (!changed) return
        persist()
        queueAddonChanges(changedManifestUrls = setOf(manifestUrl))
        pushToServer()
        if (shouldRefresh) {
            refreshAddon(manifestUrl)
        }
    }

    /**
     * Gives an installed source a name of its own, or clears it back to the manifest's name.
     *
     * The stored name is what the add-on list, the search field and the source transfer file use,
     * so a long list of hosts can read as the things they actually are.
     */
    fun renameAddon(manifestUrl: String, name: String?) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        val trimmed = name?.trim()?.takeIf { it.isNotEmpty() }
        var changed = false
        _uiState.update { current ->
            current.copy(
                addons = current.addons.map { addon ->
                    if (addon.manifestUrl != manifestUrl) return@map addon
                    val normalized = trimmed?.takeIf { it != addon.manifest?.name }
                    if (addon.userSetName == normalized) return@map addon
                    changed = true
                    addon.copy(userSetName = normalized)
                },
            )
        }
        if (!changed) return
        persist()
        queueAddonChanges(changedManifestUrls = setOf(manifestUrl))
        pushToServer()
    }

    /**
     * Copies the source settings of [sourceProfileId] onto the active profile: the order of the
     * sources both profiles have, the names the viewer gave them, and the catalog values chosen
     * on those sources.
     *
     * A source only the active profile has keeps its place at the end, its name and its values,
     * and no source is installed or removed, so a copy never changes which sources answer. The
     * enabled switch belongs to the profile it is in and is not copied either. A profile that
     * never opened its sources holds no list, so nothing is written and false comes back, which
     * lets the caller say so instead of pretending it copied.
     */
    fun copyPreferencesFromProfile(sourceProfileId: Int): Boolean {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return false
        if (!initialized) initialize()
        val sourceStorageProfileId = addonStorageProfileId(sourceProfileId)
        if (sourceStorageProfileId == currentProfileId) return false

        val activeAddons = _uiState.value.addons
        if (activeAddons.isEmpty()) return false

        val sourceOrder = dedupeManifestUrls(AddonStorage.loadInstalledAddonUrls(sourceStorageProfileId))
        val sourceNames = AddonCustomNames.load(sourceStorageProfileId)
        val activeUrls = activeAddons.mapTo(mutableSetOf(), ManagedAddon::manifestUrl)
        val sharedManifestUrls = sourceOrder.filterTo(mutableSetOf()) { url -> url in activeUrls }
        val copiedAddons = copiedSourceSettings(
            active = activeAddons,
            sourceOrder = sourceOrder,
            sourceNames = sourceNames,
        )
        if (sharedManifestUrls.isEmpty() && copiedAddons == activeAddons) return false

        val settingsChanged = copiedAddons != activeAddons
        if (settingsChanged) {
            _uiState.update { current -> current.copy(addons = copiedAddons) }
        }
        val catalogValuesChanged = AddonCatalogExtraValues.copyValuesFromProfile(
            sourceProfileId = sourceStorageProfileId,
            targetProfileId = currentProfileId,
            manifestUrls = sharedManifestUrls,
        )
        if (settingsChanged) {
            persist()
            queueAddonChanges(
                changedManifestUrls = copiedAddons.mapTo(mutableSetOf(), ManagedAddon::manifestUrl),
            )
            pushToServer()
        }
        log.i {
            "copyPreferencesFromProfile() — order/names=$settingsChanged, catalog values=$catalogValuesChanged"
        }
        return settingsChanged || catalogValuesChanged
    }

    fun refreshAll() {
        _uiState.value.addons.filter { it.enabled }.distinctBy { it.manifestUrl }.forEach { addon ->
            refreshAddon(
                manifestUrl = addon.manifestUrl,
                forceRefresh = true,
            )
        }
    }

    fun refreshAddon(
        manifestUrl: String,
        forceRefresh: Boolean = false,
        staggerIndex: Int = 0,
        showProgress: Boolean = true,
    ) {
        val existingJob = activeRefreshJobs[manifestUrl]
        if (existingJob?.isActive == true) return

        if (showProgress) markRefreshing(manifestUrl)
        val profileId = currentProfileId
        var refreshJob: Job? = null
        refreshJob = scope.launch {
            try {
                if (staggerIndex > 0) {
                    delay(staggerIndex.coerceAtMost(MAX_MANIFEST_STAGGER_SLOTS) * MANIFEST_REFRESH_STAGGER_MS)
                }
                val result = runCatching {
                    val payload = fetchAddonResponseText(
                        url = manifestUrl,
                        forceRefresh = forceRefresh,
                        gate = manifestRefreshSemaphore,
                    )
                    val manifest = AddonManifestParser.parse(
                        manifestUrl = manifestUrl,
                        payload = payload,
                    )
                    CachedManifestStore.save(
                        profileId = profileId,
                        manifestUrl = manifestUrl,
                        payload = payload,
                    )
                    manifest
                }.onFailure { error ->
                    // A profile switch cancels this refresh: that is not a manifest that
                    // failed to load, so it never becomes the error under a source.
                    if (error is CancellationException) throw error
                }

                _uiState.update { current ->
                    current.copy(
                        addons = current.addons.map { addon ->
                            if (addon.manifestUrl != manifestUrl) {
                                addon
                            } else {
                                result.fold(
                                    onSuccess = { manifest ->
                                        addon.copy(
                                            manifest = manifest,
                                            isRefreshing = false,
                                            errorMessage = null,
                                        )
                                    },
                                    onFailure = { error ->
                                        log.w { "refreshAddon() — the manifest did not load" }
                                        addon.copy(
                                            isRefreshing = false,
                                            // A silent revalidation that fails keeps the manifest
                                            // already on screen and drops any error it carried:
                                            // the source is still there, only this ask failed.
                                            // Only a first load has nothing to draw but the error.
                                            errorMessage = if (addon.manifest == null) {
                                                // Never the exception's own text: that is how a raw
                                                // NSError dump ended up as the line under a source.
                                                getString(Res.string.addon_source_unreachable)
                                            } else {
                                                null
                                            },
                                        )
                                    },
                                )
                            }
                        },
                    )
                }
            } finally {
                if (activeRefreshJobs[manifestUrl] === refreshJob) {
                    activeRefreshJobs.remove(manifestUrl)
                }
            }
        }
        activeRefreshJobs[manifestUrl] = refreshJob
    }

    private fun queueAddonChanges(
        changedManifestUrls: Set<String> = emptySet(),
        deletedManifestUrls: Set<String> = emptySet(),
    ) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        if (authState.isAnonymous) return
        val userId = authState.userId
        val profileId = currentProfileId
        val changedUrls = changedManifestUrls.mapTo(mutableSetOf(), ::ensureManifestSuffix)
        val deletedUrls = deletedManifestUrls.mapTo(mutableSetOf(), ::ensureManifestSuffix)
        val mutations = _uiState.value.addons
            .distinctBy { ensureManifestSuffix(it.manifestUrl) }
            .mapIndexedNotNull { index, addon ->
                val manifestUrl = ensureManifestSuffix(addon.manifestUrl)
                if (manifestUrl !in changedUrls) return@mapIndexedNotNull null
                val safeUrl = AddonConfigSecretStore.safeRemoteManifestUrl(
                    manifestUrl,
                    addon.manifest?.configFields.orEmpty(),
                ) ?: return@mapIndexedNotNull null
                PendingUserAddonMutation(
                    addonId = safeUrl,
                    manifestUrl = safeUrl,
                    name = addon.userSetName?.takeIf(String::isNotBlank) ?: addon.manifest?.name,
                    enabled = addon.enabled,
                    config = JsonObject(mapOf("sort_order" to JsonPrimitive(index))),
                )
            } + deletedUrls.mapNotNull { manifestUrl ->
                AddonConfigSecretStore.safeRemoteManifestUrl(manifestUrl)?.let { safeUrl ->
                    PendingUserAddonMutation(addonId = safeUrl)
                }
            }
        if (mutations.isEmpty()) return
        AccountUserAddonSyncOutbox.record(
            PendingUserAddonChange(accountId = userId, profileId = profileId, mutations = mutations),
        )
    }

    private fun pushToServer() {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        if (authState.isAnonymous) return
        val userId = authState.userId
        val profileId = currentProfileId
        pushJobsByProfile[profileId]?.cancel()
        var pushJob: Job? = null
        pushJob = scope.launch {
            try {
                delay(ADDON_PUSH_DEBOUNCE_MS)
                if (currentProfileId != profileId || !isCurrentSupabaseAccount(userId)) return@launch
                flushPendingToServer(userId, profileId)
            } catch (error: CancellationException) {
                throw error
            } catch (error: Throwable) {
                if (AuthRepository.signOutIfSessionInvalid(error, "Addon push")) return@launch
                log.e(error) { "pushToServer() — FAILED; pending edits are retained" }
            } finally {
                if (pushJobsByProfile[profileId] === pushJob) {
                    pushJobsByProfile.remove(profileId)
                }
            }
        }
        pushJobsByProfile[profileId] = pushJob
    }

    private suspend fun flushPendingToServer(userId: String, profileId: Int) {
        if (currentProfileId != profileId || !isCurrentSupabaseAccount(userId)) return
        val pending = AccountUserAddonSyncOutbox.pendingFor(userId, profileId) ?: return
        val safeMutations = pending.mutations.mapNotNull(::sanitizePendingAddonMutation)
        if (safeMutations.isEmpty()) {
            AccountUserAddonSyncOutbox.clearIfMatches(pending)
            return
        }
        val safePending = pending.copy(mutations = safeMutations)
        val upserts = safePending.mutations.mapNotNull { mutation ->
            val manifestUrl = mutation.manifestUrl ?: return@mapNotNull null
            AddonWriteRow(
                userId = userId,
                addonId = mutation.addonId,
                manifestUrl = manifestUrl,
                name = mutation.name,
                enabled = mutation.enabled,
                config = safeAddonSyncConfig(mutation.config),
            )
        }
        if (upserts.isNotEmpty()) {
            SupabaseProvider.client.postgrest.from("user_addons")
                .upsert(upserts) { onConflict = "user_id,addon_id" }
        }
        safePending.mutations.filter { it.manifestUrl == null }.forEach { mutation ->
            if (currentProfileId != profileId || !isCurrentSupabaseAccount(userId)) return
            SupabaseProvider.client.postgrest.from("user_addons").delete {
                filter {
                    eq("user_id", userId)
                    eq("addon_id", mutation.addonId)
                }
            }
        }
        if (currentProfileId != profileId || !isCurrentSupabaseAccount(userId)) return
        AccountUserAddonSyncOutbox.clearIfMatches(safePending)
        log.d { "flushPendingToServer() — synced ${safePending.mutations.size} add-on changes" }
    }

    private fun markRefreshing(manifestUrl: String) {
        _uiState.update { current ->
            current.copy(
                addons = current.addons.map { addon ->
                    if (addon.manifestUrl == manifestUrl) {
                        addon.copy(
                            isRefreshing = true,
                            errorMessage = null,
                        )
                    } else {
                        addon
                    }
                },
            )
        }
    }

    /**
     * Installs the bundled default add-ons the first time a profile has none, so the app opens on
     * working catalogs instead of an empty home screen. The marker is persisted, so removing them
     * afterwards is remembered and they never come back on their own.
     */
    private fun seedDefaultAddonsIfNeeded(profileId: Int) {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return
        if (AddonStorage.areDefaultAddonsSeeded(profileId)) return
        if (defaultAddonSeedJob?.isActive == true) return

        val defaultUrls = DefaultAddonSources.mapTo(mutableSetOf()) { it.manifestUrl }
        val existingUrls = _uiState.value.addons.map { it.manifestUrl }
        if (defaultUrls.all { it in existingUrls }) {
            // Every bundled add-on is already installed; remember it so this stops running.
            AddonStorage.markDefaultAddonsSeeded(profileId)
            return
        }

        var seedJob: Job? = null
        seedJob = scope.launch {
            val alreadyInstalled = _uiState.value.addons.mapTo(mutableSetOf()) { it.manifestUrl }
            val results = coroutineScope {
                DefaultAddonSources.map { source ->
                    async {
                        if (currentProfileId != profileId || source.manifestUrl in alreadyInstalled) {
                            return@async false
                        }
                        val manifest = runCatching {
                            val payload = fetchAddonResponseText(
                                url = source.manifestUrl,
                                gate = manifestRefreshSemaphore,
                            )
                            val parsed = AddonManifestParser.parse(
                                manifestUrl = source.manifestUrl,
                                payload = payload,
                            )
                            CachedManifestStore.save(
                                profileId = profileId,
                                manifestUrl = source.manifestUrl,
                                payload = payload,
                            )
                            parsed
                        }.onFailure { if (it is CancellationException) throw it }
                            .getOrNull() ?: return@async false
                        if (currentProfileId != profileId) return@async false

                        _uiState.update { current ->
                            if (current.addons.any { it.manifestUrl == source.manifestUrl }) {
                                current
                            } else {
                                current.copy(
                                    addons = current.addons + ManagedAddon(
                                        manifestUrl = source.manifestUrl,
                                        manifest = manifest,
                                        isRefreshing = false,
                                        errorMessage = null,
                                    ),
                                )
                            }
                        }
                        true
                    }
                }.awaitAll()
            }
            if (currentProfileId != profileId) return@launch
            log.d { "seedDefaultAddonsIfNeeded() — fetched ${results.count { it }} bundled manifests concurrently" }

            val seededUrls = _uiState.value.addons.map { it.manifestUrl }
            if (seededUrls.isEmpty()) {
                log.w { "seedDefaultAddonsIfNeeded() — nothing installed; retrying on the next launch" }
                return@launch
            }
            if (defaultUrls.any { it !in seededUrls }) {
                log.w { "seedDefaultAddonsIfNeeded() — some sources are unreachable this time" }
            }

            persist()
            queueAddonChanges(changedManifestUrls = defaultUrls)
            pushToServer()
            // Home shelves are built from the catalog settings, which otherwise only the settings
            // screen refreshes; without this a first launch would still look empty. It publishes UI
            // state, so it runs on the main dispatcher rather than this background one.
            withContext(Dispatchers.Main) {
                HomeCatalogSettingsRepository.syncCatalogs(_uiState.value.addons.enabledAddons())
            }
            AddonStorage.markDefaultAddonsSeeded(profileId)
            log.i { "seedDefaultAddonsIfNeeded() — bundled add-ons installed" }
        }
        defaultAddonSeedJob = seedJob
    }

    /**
     * Removes the bundled sources from this profile and installs them again in the order the
     * bundle lists them, leaving the user's own sources untouched. Returns how many installed.
     */
    suspend fun resetBuiltInSources(): Int {
        if (isUsingPrimaryAddonsFromSecondaryProfile()) return 0
        val profileId = currentProfileId
        val builtInUrls = DefaultAddonSources.mapTo(mutableSetOf()) { source -> source.manifestUrl }

        _uiState.update { current ->
            current.copy(addons = current.addons.filterNot { addon -> addon.manifestUrl in builtInUrls })
        }
        builtInUrls.forEach { url -> CachedManifestStore.remove(profileId, url) }
        persist()

        val installed = coroutineScope {
            DefaultAddonSources.map { source ->
                async {
                    if (currentProfileId != profileId) return@async null
                    runCatching {
                        val payload = fetchAddonResponseText(
                            url = source.manifestUrl,
                            gate = manifestRefreshSemaphore,
                        )
                        val manifest = AddonManifestParser.parse(
                            manifestUrl = source.manifestUrl,
                            payload = payload,
                        )
                        CachedManifestStore.save(
                            profileId = profileId,
                            manifestUrl = source.manifestUrl,
                            payload = payload,
                        )
                        ManagedAddon(
                            manifestUrl = source.manifestUrl,
                            manifest = manifest,
                            isRefreshing = false,
                            errorMessage = null,
                        )
                    }.onFailure { if (it is CancellationException) throw it }
                        .getOrNull()
                }
            }.awaitAll()
        }.filterNotNull()
        if (currentProfileId != profileId) return 0

        _uiState.update { current ->
            val userAddons = current.addons.filterNot { addon -> addon.manifestUrl in builtInUrls }
            current.copy(addons = installed + userAddons)
        }
        persist()
        queueAddonChanges(changedManifestUrls = builtInUrls)
        pushToServer()
        withContext(Dispatchers.Main) {
            HomeCatalogSettingsRepository.syncCatalogs(_uiState.value.addons.enabledAddons())
        }
        log.i { "resetBuiltInSources() — reinstalled ${installed.size} bundled sources" }
        return installed.size
    }

    private fun persist() {
        val addons = _uiState.value.addons
        AddonStorage.saveInstalledAddonUrls(
            currentProfileId,
            dedupeManifestUrls(addons.map { it.manifestUrl }),
        )
        AddonStorage.saveAddonEnabledStates(
            currentProfileId,
            addons.associate { it.manifestUrl to it.enabled },
        )
        AddonCustomNames.save(
            profileId = currentProfileId,
            names = addons.mapNotNull { addon ->
                val name = addon.userSetName?.trim()
                    ?.takeIf { it.isNotEmpty() && it != addon.manifest?.name }
                name?.let { addon.manifestUrl to it }
            }.toMap(),
        )
    }

    private fun loadLocalEnabledStates(): Map<String, Boolean> =
        AddonStorage.loadAddonEnabledStates(currentProfileId)
            .mapKeys { (url, _) -> ensureManifestSuffix(url) }

    private fun cancelActiveRefreshes() {
        activeRefreshJobs.values.forEach(Job::cancel)
        activeRefreshJobs.clear()
    }

    private fun resolveEffectiveProfileId(profileId: Int): Int {
        val active = ProfileRepository.state.value.activeProfile
        return if (active != null && active.profileIndex != 1 && active.usesPrimaryAddons) 1 else profileId
    }

    /**
     * The profile whose stored source list belongs to [profileId]: a profile that shares the
     * primary profile's add-ons has no list of its own, so its settings live on profile 1.
     */
    private fun addonStorageProfileId(profileId: Int): Int {
        val profile = ProfileRepository.state.value.profiles.firstOrNull { it.profileIndex == profileId }
            ?: return profileId
        return if (profile.profileIndex != 1 && profile.usesPrimaryAddons) 1 else profileId
    }

    private fun isUsingPrimaryAddonsFromSecondaryProfile(): Boolean {
        val active = ProfileRepository.state.value.activeProfile
        return active != null && active.profileIndex != 1 && active.usesPrimaryAddons
    }
}

private fun ManagedAddon?.toPendingAddon(
    manifestUrl: String,
    userSetName: String? = null,
    enabled: Boolean? = null,
): ManagedAddon =
    when {
        this == null -> ManagedAddon(
            manifestUrl = manifestUrl,
            isRefreshing = enabled ?: true,
            userSetName = userSetName,
            enabled = enabled ?: true,
        )
        manifest != null -> copy(
            manifestUrl = manifestUrl,
            isRefreshing = false,
            userSetName = userSetName ?: this.userSetName,
            enabled = enabled ?: this.enabled,
        )
        isRefreshing -> copy(
            manifestUrl = manifestUrl,
            userSetName = userSetName ?: this.userSetName,
            enabled = enabled ?: this.enabled,
        )
        else -> copy(
            manifestUrl = manifestUrl,
            isRefreshing = enabled ?: this.enabled,
            errorMessage = null,
            userSetName = userSetName ?: this.userSetName,
            enabled = enabled ?: this.enabled,
        )
    }

/**
 * An add-on restored at launch: the manifest already in memory wins, then the copy kept
 * from the last launch, and only an add-on with neither is left waiting on the network.
 */
private fun ManagedAddon?.toRestoredAddon(
    manifestUrl: String,
    cached: CachedManifest?,
    userSetName: String? = null,
    enabled: Boolean? = null,
): ManagedAddon {
    val pending = toPendingAddon(
        manifestUrl = manifestUrl,
        userSetName = userSetName,
        enabled = enabled,
    )
    val manifest = this?.manifest ?: cached?.manifest ?: return pending
    return pending.copy(
        manifest = manifest,
        isRefreshing = false,
        errorMessage = null,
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
    require(trimmed.isNotEmpty()) { localizedUiText("Enter an addon URL.") { getString(Res.string.addons_error_enter_url) } }

    val normalizedScheme = when {
        trimmed.startsWith("http://") || trimmed.startsWith("https://") -> trimmed
        trimmed.startsWith("stremio://") -> "https://${trimmed.removePrefix("stremio://")}"
        else -> "https://$trimmed"
    }

    val withoutFragment = normalizedScheme.substringBefore("#")
    val query = withoutFragment.substringAfter("?", "")
    val path = withoutFragment.substringBefore("?").trimEnd('/')
    val manifestPath = if (path.endsWith("/manifest.json")) {
        path
    } else {
        "$path/manifest.json"
    }

    return if (query.isEmpty()) manifestPath else "$manifestPath?$query"
}
