package com.nuvio.app.features.addons

import co.touchlab.kermit.Logger
import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
import com.nuvio.app.features.profiles.ProfileRepository
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Fetches the add-ons an installed source lists through its `addon_catalog` resource and keeps
 * them for the directory screen. The request is the catalog's own link, so a configured source
 * carries its settings into the directory it serves.
 *
 * The listing is kept on disk, so reopening a directory shows the last good answer at once and
 * revalidates it in the background; while the screen stays open it re-asks every
 * [AddonDirectoryRevalidateIntervalMs], so an edit on the source lands here without a reopen.
 */
object AddonDirectoryRepository {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val log = Logger.withTag("AddonDirectoryRepository")
    private val _uiState = MutableStateFlow(AddonDirectoryUiState())
    val uiState: StateFlow<AddonDirectoryUiState> = _uiState.asStateFlow()
    private val revalidationGate = AddonDirectoryRevalidationGate()
    private val activeDirectory = MutableStateFlow<ActiveDirectory?>(null)

    private var loadJob: Job? = null
    private var revalidateJob: Job? = null

    private data class ActiveDirectory(
        val manifestUrl: String,
        val catalog: AddonCatalogRef,
    )

    fun open(
        manifestUrl: String,
        catalog: AddonCatalogRef,
    ) {
        loadJob?.cancel()
        activeDirectory.value = ActiveDirectory(manifestUrl, catalog)
        // The last good listing is drawn at once; the fetch below replaces it when the source
        // answers, and only an empty cache makes the screen wait.
        val cached = readCachedEntries(manifestUrl, catalog, installedUrls())
        _uiState.value = AddonDirectoryUiState(
            manifestUrl = manifestUrl,
            title = catalog.name,
            isLoading = cached == null,
            entries = cached?.entries ?: emptyList(),
            fetchedAtMs = cached?.fetchedAtMs ?: 0L,
            isRefreshing = cached != null,
        )
        revalidateJob?.cancel()
        loadJob = scope.launch { loadAndRevalidate(manifestUrl, catalog) }
    }

    /**
     * Re-asks the open directory's source now; used when the app comes back to the foreground.
     * It runs beside the periodic loop rather than replacing it, so the cadence survives a
     * foreground return instead of being reset by one.
     */
    fun requestRevalidation() {
        val active = activeDirectory.value ?: return
        val manifestUrl = active.manifestUrl.takeIf(String::isNotBlank) ?: return
        if (revalidateJob?.isActive == true) return
        revalidateJob = scope.launch { revalidateOnce(manifestUrl, active.catalog) }
    }

    private suspend fun loadAndRevalidate(
        manifestUrl: String,
        catalog: AddonCatalogRef,
    ) {
        // A newly opened directory must wait for a cancelled prior fetch to release the gate;
        // silently skipping this first request could otherwise leave the new screen stale for minutes.
        revalidateOnce(manifestUrl, catalog, waitForExisting = true)
        while (true) {
            delay(AddonDirectoryRevalidateIntervalMs)
            revalidateOnce(manifestUrl, catalog)
        }
    }

    private suspend fun revalidateOnce(
        manifestUrl: String,
        catalog: AddonCatalogRef,
        waitForExisting: Boolean = false,
    ) {
        if (waitForExisting) {
            revalidationGate.run { revalidateAndPublish(manifestUrl, catalog) }
        } else {
            revalidationGate.runIfIdle { revalidateAndPublish(manifestUrl, catalog) }
        }
    }

    private suspend fun revalidateAndPublish(
        manifestUrl: String,
        catalog: AddonCatalogRef,
    ) {
        val result = fetchAndParse(manifestUrl, catalog)
        if (result.isFailure) {
            val failure = result.exceptionOrNull()
            if (failure is CancellationException) throw failure
            log.w(failure) { "open() — the add-on directory did not load" }
        }
        val fetched = result.getOrNull()
        _uiState.update { current ->
            val active = activeDirectory.value
            if (
                active == null ||
                !isActiveAddonDirectoryRequest(
                    currentManifestUrl = current.manifestUrl,
                    requestedManifestUrl = manifestUrl,
                    activeManifestUrl = active.manifestUrl,
                    requestedCatalog = catalog,
                    activeCatalog = active.catalog,
                )
            ) {
                current
            } else if (fetched != null) {
                current.copy(
                    isLoading = false,
                    isRefreshing = false,
                    entries = fetched.entries,
                    fetchedAtMs = fetched.fetchedAtMs,
                    errorMessage = null,
                )
            } else if (current.entries.isEmpty()) {
                current.copy(
                    isLoading = false,
                    isRefreshing = false,
                    entries = emptyList(),
                    // A failed load is marked with a blank line and the screen draws its own
                    // localized sentence. An exception's message is a developer's diagnostic —
                    // for a request that never left the device it is a whole NSError dump with
                    // the failing 127.0.0.1 URL inside — and it used to be drawn as the answer.
                    errorMessage = "",
                )
            } else {
                // The last good listing stays on screen; a failed revalidation must not
                // blank a directory the viewer is already reading.
                current.copy(isLoading = false, isRefreshing = false)
            }
        }
    }

    private data class DirectoryFetch(
        val entries: List<AddonDirectoryEntry>,
        val fetchedAtMs: Long,
    )

    private suspend fun fetchAndParse(
        manifestUrl: String,
        catalog: AddonCatalogRef,
    ): Result<DirectoryFetch> {
        val installed = installedUrls()
        val result = runCatching {
            val payload = fetchDirectoryPayload(manifestUrl = manifestUrl, catalog = catalog)
            withContext(Dispatchers.Default) {
                val fetchedAtMs = EpisodeReleaseDatePlatform.nowEpochMs()
                // Parse first, cache second: a payload that does not parse must never replace
                // the last good listing on disk.
                val entries = AddonDirectoryParser.parse(
                    payload = payload,
                    installedManifestUrls = installed,
                )
                    // Alphabetical, with what is already installed at the end: the order a
                    // server happens to list its directory in should not read as random.
                    .sortedWith(
                        compareBy<AddonDirectoryEntry> { entry -> entry.isInstalled }
                            .thenBy { entry -> entry.name.lowercase() },
                    )
                if (payload.length <= MaxCachedDirectoryPayloadChars) {
                    AddonStorage.saveStartupCache(
                        profileId = ProfileRepository.activeProfileId,
                        name = addonDirectoryCacheName(manifestUrl, catalog.type, catalog.id),
                        payload = "$fetchedAtMs\n$payload",
                    )
                }
                DirectoryFetch(entries = entries, fetchedAtMs = fetchedAtMs)
            }
        }
        return result.onFailure { if (it is CancellationException) throw it }
    }

    private fun installedUrls(): Set<String> = AddonRepository.uiState.value.addons
        .mapTo(mutableSetOf()) { addon -> addon.manifestUrl }

    private fun readCachedEntries(
        manifestUrl: String,
        catalog: AddonCatalogRef,
        installed: Set<String>,
    ): DirectoryFetch? {
        val raw = AddonStorage.loadStartupCache(
            profileId = ProfileRepository.activeProfileId,
            name = addonDirectoryCacheName(manifestUrl, catalog.type, catalog.id),
        )?.takeIf { it.isNotBlank() } ?: return null
        val fetchedAtMs = raw.substringBefore('\n').toLongOrNull() ?: return null
        val payload = raw.substringAfter('\n', "")
        if (payload.isBlank()) return null
        val entries = runCatching {
            AddonDirectoryParser.parse(payload = payload, installedManifestUrls = installed)
                .sortedWith(
                    compareBy<AddonDirectoryEntry> { entry -> entry.isInstalled }
                        .thenBy { entry -> entry.name.lowercase() },
                )
        }.getOrNull() ?: return null
        return DirectoryFetch(entries = entries, fetchedAtMs = fetchedAtMs)
    }

    /**
     * The directory a source serves is the `addon_catalog` resource, so the request has to go to
     * `{base}/addon_catalog/{type}/{id}.json`. It used to be sent to `/catalog/...`, which is the
     * ordinary catalog endpoint: a source that only serves a directory answered that with an
     * HTTP error, or listed something else. A source that does serve the list as a plain catalog
     * is still accepted through the fallback.
     */
    private suspend fun fetchDirectoryPayload(
        manifestUrl: String,
        catalog: AddonCatalogRef,
    ): String {
        var lastFailure: Throwable? = null
        for (resource in listOf("addon_catalog", "catalog")) {
            val url = buildAddonResourceUrl(
                manifestUrl = manifestUrl,
                resource = resource,
                type = catalog.type,
                id = catalog.id,
            )
            val outcome = runCatching { fetchAddonResponseText(url = url, forceRefresh = true) }
                .onFailure { if (it is CancellationException) throw it }
            outcome.getOrNull()?.let { return it }
            lastFailure = outcome.exceptionOrNull()
        }
        throw lastFailure ?: IllegalStateException("Add-on directory request failed")
    }

    /** Marks an entry installed as soon as the add-on list accepts it, without refetching. */
    fun markInstalled(manifestUrl: String) {
        val normalized = ensureAddonManifestUrl(manifestUrl)
        _uiState.update { current ->
            current.copy(
                entries = current.entries.map { entry ->
                    if (entry.manifestUrl == normalized) entry.copy(isInstalled = true) else entry
                },
            )
        }
    }

    fun close() {
        loadJob?.cancel()
        loadJob = null
        revalidateJob?.cancel()
        revalidateJob = null
        activeDirectory.value = null
        _uiState.value = AddonDirectoryUiState()
    }

    /** A directory payload bigger than this is not worth keeping between launches. */
    private const val MaxCachedDirectoryPayloadChars = 2_000_000
}
