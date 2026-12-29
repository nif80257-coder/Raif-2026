package com.nuvio.app.features.downloads

import com.nuvio.app.core.concurrent.runCatchingCancellable
import com.nuvio.app.core.deeplink.buildDownloadsDeepLinkUrl
import com.nuvio.app.core.i18n.localizedSeasonEpisodeCode
import com.nuvio.app.core.i18n.localizedUiText
import com.nuvio.app.core.network.NetworkConnectionMonitor
import com.nuvio.app.core.network.NetworkConnectionType
import com.nuvio.app.core.sync.AppForegroundMonitor
import com.nuvio.app.features.notifications.EpisodeReleaseNotificationPlatform
import com.nuvio.app.features.notifications.EpisodeReleaseNotificationRequest
import com.nuvio.app.features.player.SubtitleRequestExtras
import com.nuvio.app.features.player.addonSubtitleRequests
import com.nuvio.app.features.streams.StreamItem
import com.nuvio.app.features.watchprogress.CurrentDateProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.update
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import nuvio.composeapp.generated.resources.*
import org.jetbrains.compose.resources.getString

object DownloadsRepository {
    private val _uiState = MutableStateFlow(DownloadsUiState())
    val uiState: StateFlow<DownloadsUiState> = _uiState.asStateFlow()

    private val _hasUnseenCompleted = MutableStateFlow(false)
    val hasUnseenCompleted: StateFlow<Boolean> = _hasUnseenCompleted.asStateFlow()

    private val activeHandles = mutableMapOf<String, DownloadsTaskHandle>()
    private var hasLoaded = false
    private var nextDownloadOrdinal = 0L

    /**
     * How often progress reaches storage and the Live Activity.
     *
     * The platform reports progress per chunk, so persisting inside the callback would rewrite the
     * whole downloads payload — every item, encoded to JSON, into `NSUserDefaults` — thousands of
     * times for one film. The in-memory state still follows every chunk, so the screen is honest;
     * only the writes are paced. A terminal state always writes.
     */
    private const val ProgressPersistIntervalMs = 2_000L
    private val lastProgressPersistAtMs = mutableMapOf<String, Long>()

    /** A retry asks the source for a new link, which is network work and never runs on the caller. */
    private val retryScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    private val _wifiOnlyEnabled = MutableStateFlow(false)
    val wifiOnlyEnabled: StateFlow<Boolean> = _wifiOnlyEnabled.asStateFlow()

    private val _notifyOnCompleteEnabled = MutableStateFlow(false)
    val notifyOnCompleteEnabled: StateFlow<Boolean> = _notifyOnCompleteEnabled.asStateFlow()

    private val _notifyOnCompleteError = MutableStateFlow<String?>(null)
    val notifyOnCompleteError: StateFlow<String?> = _notifyOnCompleteError.asStateFlow()

    private val _downloadSortOrder = MutableStateFlow(DownloadSortOption.NewestFirst)
    val downloadSortOrder: StateFlow<DownloadSortOption> = _downloadSortOrder.asStateFlow()

    private val networkScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var networkMonitorStarted = false
    private val notificationScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    fun ensureLoaded() {
        if (hasLoaded) return
        loadFromDisk()
    }

    fun onProfileChanged() {
        loadFromDisk()
    }

    fun markCompletedSeen() {
        _hasUnseenCompleted.value = false
    }

    fun clearLocalState() {
        activeHandles.values.forEach(DownloadsTaskHandle::cancel)
        activeHandles.clear()
        lastProgressPersistAtMs.clear()
        hasLoaded = false
        _hasUnseenCompleted.value = false
        _wifiOnlyEnabled.value = false
        DownloadsStorage.saveWifiOnlyEnabled(false)
        _notifyOnCompleteEnabled.value = false
        _notifyOnCompleteError.value = null
        DownloadsStorage.saveNotifyOnCompleteEnabled(false)
        _downloadSortOrder.value = DownloadSortOption.NewestFirst
        DownloadsStorage.saveSortOrder(DownloadSortOption.NewestFirst.name)
        _uiState.value = DownloadsUiState()
        notifyLiveStatusPlatform()
    }

    fun findPlayableDownloadByVideoId(videoId: String?): DownloadItem? {
        ensureLoaded()
        val normalizedVideoId = videoId?.trim().orEmpty()
        if (normalizedVideoId.isBlank()) return null
        return _uiState.value.items.firstOrNull { item ->
            item.videoId == normalizedVideoId && item.hasPlayableLocalFile()
        }
    }

    fun findPlayableDownload(
        parentMetaId: String,
        seasonNumber: Int? = null,
        episodeNumber: Int? = null,
        videoId: String? = null,
    ): DownloadItem? {
        ensureLoaded()
        val items = _uiState.value.items
        val normalizedParentMetaId = parentMetaId.trim()

        findPlayableDownloadByVideoId(videoId)?.let { return it }

        return if (seasonNumber != null && episodeNumber != null) {
            items.firstOrNull { item ->
                item.parentMetaId == normalizedParentMetaId &&
                    item.seasonNumber == seasonNumber &&
                    item.episodeNumber == episodeNumber &&
                    item.hasPlayableLocalFile()
            }
        } else {
            items.firstOrNull { item ->
                item.parentMetaId == normalizedParentMetaId &&
                    item.seasonNumber == null &&
                    item.episodeNumber == null &&
                    item.hasPlayableLocalFile()
            }
        }
    }

    fun playableLocalFileUri(item: DownloadItem): String? {
        ensureLoaded()
        if (item.status != DownloadStatus.Completed) return null
        val resolvedUri = DownloadsPlatformDownloader.resolveLocalFileUri(
            localFileUri = item.localFileUri,
            destinationFileName = item.fileName,
        ) ?: return null

        if (resolvedUri != item.localFileUri) {
            mutateItem(item.id) { current ->
                if (current.fileName == item.fileName) {
                    current.copy(
                        localFileUri = resolvedUri,
                        updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                    )
                } else {
                    current
                }
            }
        }

        return resolvedUri
    }

    fun enqueueFromStream(
        contentType: String,
        videoId: String,
        parentMetaId: String,
        parentMetaType: String,
        title: String,
        logo: String?,
        poster: String?,
        background: String?,
        seasonNumber: Int?,
        episodeNumber: Int?,
        episodeTitle: String?,
        episodeThumbnail: String?,
        stream: StreamItem,
    ): DownloadEnqueueResult {
        ensureLoaded()

        val sourceUrl = stream.playableDirectUrl
            ?.trim()
            ?.takeIf { it.isNotBlank() }
            ?: return DownloadEnqueueResult.MissingUrl

        if (!sourceUrl.isSupportedDownloadUrl()) {
            return DownloadEnqueueResult.UnsupportedFormat
        }

        val now = DownloadsClock.nowEpochMs()
        val logicalKey = buildLogicalKey(
            parentMetaId = parentMetaId,
            seasonNumber = seasonNumber,
            episodeNumber = episodeNumber,
        )

        var replacedExisting = false
        val currentItems = _uiState.value.items.toMutableList()
        val existing = currentItems.firstOrNull { it.logicalContentKey == logicalKey }
        if (existing != null) {
            replacedExisting = true
            activeHandles.remove(existing.id)?.cancel()
            DownloadsPlatformDownloader.removeFile(playableLocalFileUri(existing) ?: existing.localFileUri)
            DownloadsPlatformDownloader.removePartialFile(existing.fileName)
            currentItems.removeAll { it.id == existing.id }
        }

        val downloadId = nextDownloadId(now)
        val fileName = buildFileName(
            title = title,
            seasonNumber = seasonNumber,
            episodeNumber = episodeNumber,
            episodeTitle = episodeTitle,
            fallbackTitle = stream.streamLabel,
            sourceUrl = sourceUrl,
            downloadId = downloadId,
        )

        val waitingForWifi = shouldWaitForWifi()
        val item = DownloadItem(
            id = downloadId,
            contentType = contentType,
            parentMetaId = parentMetaId,
            parentMetaType = parentMetaType,
            videoId = videoId,
            title = title,
            logo = logo,
            poster = poster,
            background = background,
            seasonNumber = seasonNumber,
            episodeNumber = episodeNumber,
            episodeTitle = episodeTitle,
            episodeThumbnail = episodeThumbnail,
            streamTitle = stream.streamLabel,
            streamSubtitle = stream.streamSubtitle,
            providerName = stream.addonName,
            providerAddonId = stream.addonId,
            sourceUrl = sourceUrl,
            sourceHeaders = sanitizeRequestHeaders(stream.behaviorHints.proxyHeaders?.request),
            sourceResponseHeaders = sanitizeResponseHeaders(stream.behaviorHints.proxyHeaders?.response),
            subtitleRequests = addonSubtitleRequests(
                type = contentType,
                videoId = videoId,
                extras = SubtitleRequestExtras.from(stream.behaviorHints, sourceUrl),
            ),
            sourceSubtitles = stream.externalSubtitles,
            localFileUri = null,
            fileName = fileName,
            status = if (waitingForWifi) DownloadStatus.Paused else DownloadStatus.Downloading,
            pausedForWifi = waitingForWifi,
            downloadedBytes = 0L,
            totalBytes = null,
            errorMessage = null,
            createdAtEpochMs = now,
            updatedAtEpochMs = now,
        )

        currentItems.add(0, item)
        publish(currentItems)
        persist()
        if (!waitingForWifi) startDownload(item)

        return if (replacedExisting) {
            DownloadEnqueueResult.Replaced
        } else {
            DownloadEnqueueResult.Started
        }
    }

    fun pauseDownload(downloadId: String) {
        ensureLoaded()
        val item = _uiState.value.items.firstOrNull { it.id == downloadId } ?: return
        if (item.status != DownloadStatus.Downloading) return

        activeHandles.remove(downloadId)?.cancel()
        mutateItem(downloadId) { current ->
            current.copy(
                status = DownloadStatus.Paused,
                // This is the pause the viewer asked for, so coming back to the foreground must
                // not undo it.
                pausedByBackground = false,
                pausedForWifi = false,
                updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                errorMessage = null,
            )
        }
    }

    fun pauseActiveDownloads() {
        ensureLoaded()
        downloadIdsToPause(_uiState.value.items).forEach(::pauseDownload)
    }

    /**
     * The header's resume-all: every row the viewer paused continues from where it stopped.
     *
     * Rows waiting for Wi-Fi keep waiting — [resumeDownload] only sets one running when the
     * Wi-Fi-only rule allows it — and completed or failed rows take no part.
     */
    fun resumeAllPausedDownloads() {
        ensureLoaded()
        downloadIdsToResume(_uiState.value.items).forEach(::resumeDownload)
    }

    /**
     * The app is about to be suspended, so the current transfers stop — but they are remembered
     * apart from a pause the viewer asked for. A plain [pauseActiveDownloads] used to leave them in
     * that state forever: the next launch showed paused downloads that nobody had paused.
     *
     * The row is written as paused before its handle is cancelled, so the platform's own `onPaused`
     * callback sees a row that is no longer downloading and leaves the flag alone.
     */
    fun pauseActiveDownloadsForBackground() {
        ensureLoaded()
        val downloadingIds = _uiState.value.items
            .filter { it.status == DownloadStatus.Downloading }
            .map { it.id }
        downloadingIds.forEach { downloadId ->
            mutateItem(downloadId) { current ->
                if (current.status != DownloadStatus.Downloading) {
                    current
                } else {
                    current.copy(
                        status = DownloadStatus.Paused,
                        pausedByBackground = true,
                        pausedForWifi = false,
                        updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                        errorMessage = null,
                    )
                }
            }
            activeHandles.remove(downloadId)?.cancel()
        }
    }

    /**
     * Called when the app is active again: only the rows a background transition paused resume.
     *
     * The flag travels with the row, so this also catches a row that was paused by a transition in
     * a previous run of the app — the case iOS leaves behind when it kills a backgrounded app.
     */
    fun resumeAutoPausedByBackground() {
        ensureLoaded()
        val pausedIds = _uiState.value.items
            .filter { item -> item.status == DownloadStatus.Paused && item.pausedByBackground }
            .map { item -> item.id }
        pausedIds.forEach(::resumeDownload)
    }

    fun resumeDownload(downloadId: String) {
        ensureLoaded()
        val item = _uiState.value.items.firstOrNull { it.id == downloadId } ?: return
        if (item.status != DownloadStatus.Paused && item.status != DownloadStatus.Failed) return

        if (shouldWaitForWifi()) {
            val waiting = item.copy(
                status = DownloadStatus.Paused,
                pausedByBackground = false,
                pausedForWifi = true,
                errorMessage = null,
                localFileUri = null,
                updatedAtEpochMs = DownloadsClock.nowEpochMs(),
            )
            replaceItem(waiting)
            persist()
            return
        }

        val reset = item.copy(
            status = DownloadStatus.Downloading,
            pausedByBackground = false,
            pausedForWifi = false,
            errorMessage = null,
            localFileUri = null,
            updatedAtEpochMs = DownloadsClock.nowEpochMs(),
        )

        replaceItem(reset)
        persist()
        startDownload(reset)
    }

    fun setWifiOnlyEnabled(enabled: Boolean) {
        ensureLoaded()
        if (_wifiOnlyEnabled.value == enabled) return
        _wifiOnlyEnabled.value = enabled
        DownloadsStorage.saveWifiOnlyEnabled(enabled)
        if (enabled) {
            ensureNetworkMonitorStarted()
            applyWifiOnlyPolicy()
        } else {
            resumeDownloadsWaitingForWifi()
        }
    }

    /** Sends a local notification when a download finishes while the app is in the background. */
    fun setNotifyOnCompleteEnabled(enabled: Boolean) {
        ensureLoaded()
        _notifyOnCompleteError.value = null
        if (!enabled) {
            _notifyOnCompleteEnabled.value = false
            DownloadsStorage.saveNotifyOnCompleteEnabled(false)
            return
        }
        if (_notifyOnCompleteEnabled.value) return

        _notifyOnCompleteEnabled.value = true
        notificationScope.launch {
            val granted = runCatchingCancellable {
                EpisodeReleaseNotificationPlatform.requestAuthorization()
            }.getOrDefault(false)
            if (granted) {
                if (_notifyOnCompleteEnabled.value) {
                    DownloadsStorage.saveNotifyOnCompleteEnabled(true)
                }
            } else {
                _notifyOnCompleteEnabled.value = false
                DownloadsStorage.saveNotifyOnCompleteEnabled(false)
                _notifyOnCompleteError.value = runCatchingCancellable {
                    getString(Res.string.downloads_notify_on_complete_permission_denied)
                }.getOrNull()
            }
        }
    }

    /** The order completed downloads are shown in; the active section keeps its own order. */
    fun setDownloadSortOrder(option: DownloadSortOption) {
        ensureLoaded()
        if (_downloadSortOrder.value == option) return
        _downloadSortOrder.value = option
        DownloadsStorage.saveSortOrder(option.name)
    }

    /**
     * Restarts a failed download on a **fresh** link.
     *
     * A signed source address dies on its own schedule, and retrying the stored one only repeats the
     * 403: the source is asked again for this title and the row that carried the same name is taken,
     * falling back to its first playable link. A paused download keeps its address and resumes where
     * it stopped, which is what the platform downloader does with the `.part` file and a `Range`
     * request.
     *
     * When the address does change, the partial file is dropped: bytes of one mirror followed by
     * bytes of another do not make a playable file, and the progress starts from zero to say so.
     */
    fun retryDownload(downloadId: String) {
        ensureLoaded()
        val item = _uiState.value.items.firstOrNull { it.id == downloadId } ?: return
        if (item.status == DownloadStatus.Paused || item.status == DownloadStatus.Downloading) {
            resumeDownload(downloadId)
            return
        }
        if (item.status != DownloadStatus.Failed) return

        retryScope.launch {
            val freshUrl = resolveFreshDownloadUrl(item)?.takeIf { it.isNotBlank() }
            if (freshUrl == null) {
                // The source was asked again and had nothing to give — it was removed, left
                // disabled, or answered with no link. Restarting the address that already failed
                // would only repeat the same 403 and rewrite the row as if something had changed.
                val unavailableMessage = getString(Res.string.addon_source_unreachable)
                mutateItem(item.id) { current ->
                    if (current.status != DownloadStatus.Failed) {
                        current
                    } else {
                        current.copy(
                            errorMessage = unavailableMessage,
                            updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                        )
                    }
                }
                return@launch
            }

            val addressChanged = freshUrl != item.sourceUrl
            if (addressChanged) {
                DownloadsPlatformDownloader.removePartialFile(item.fileName)
                lastProgressPersistAtMs.remove(item.id)
            }

            val waitingForWifi = shouldWaitForWifi()
            val next = item.copy(
                sourceUrl = freshUrl,
                status = if (waitingForWifi) DownloadStatus.Paused else DownloadStatus.Downloading,
                pausedByBackground = false,
                pausedForWifi = waitingForWifi,
                localFileUri = null,
                downloadedBytes = if (addressChanged) 0L else item.downloadedBytes,
                totalBytes = if (addressChanged) null else item.totalBytes,
                errorMessage = null,
                updatedAtEpochMs = DownloadsClock.nowEpochMs(),
            )
            replaceItem(next)
            persist()
            if (!waitingForWifi) startDownload(next)
        }
    }

    internal fun reattachBackgroundDownload(downloadId: String) {
        if (!hasLoaded) return
        val item = _uiState.value.items.firstOrNull { it.id == downloadId } ?: return
        activeHandles.remove(downloadId)?.cancel()
        val restored = DownloadsPlatformDownloader.restoreItem(item)
        replaceItem(restored)
        persist()
        if (restored.status == DownloadStatus.Downloading) {
            if (shouldWaitForWifi()) {
                pauseActiveDownloadsForWifi()
            } else {
                startDownload(restored)
            }
        }
    }

    fun cancelDownload(downloadId: String) {
        ensureLoaded()
        val item = _uiState.value.items.firstOrNull { it.id == downloadId } ?: return

        activeHandles.remove(downloadId)?.cancel()
        lastProgressPersistAtMs.remove(downloadId)
        DownloadsPlatformDownloader.removeFile(playableLocalFileUri(item) ?: item.localFileUri)
        DownloadsPlatformDownloader.removePartialFile(item.fileName)

        publish(_uiState.value.items.filterNot { it.id == downloadId })
        persist()
    }

    fun removeDownloads(downloadIds: Collection<String>) {
        ensureLoaded()
        val ids = downloadIds.toSet()
        if (ids.isEmpty()) return
        _uiState.value.items
            .filter { it.id in ids }
            .forEach { item ->
                activeHandles.remove(item.id)?.cancel()
                lastProgressPersistAtMs.remove(item.id)
                DownloadsPlatformDownloader.removeFile(playableLocalFileUri(item) ?: item.localFileUri)
                DownloadsPlatformDownloader.removePartialFile(item.fileName)
            }
        publish(_uiState.value.items.filterNot { it.id in ids })
        persist()
    }

    private fun loadFromDisk() {
        _hasUnseenCompleted.value = false
        hasLoaded = true
        _wifiOnlyEnabled.value = DownloadsStorage.loadWifiOnlyEnabled() == true
        if (_wifiOnlyEnabled.value) ensureNetworkMonitorStarted()
        _notifyOnCompleteEnabled.value = DownloadsStorage.loadNotifyOnCompleteEnabled() == true
        _notifyOnCompleteError.value = null
        _downloadSortOrder.value = DownloadsStorage.loadSortOrder()
            ?.let { stored -> DownloadSortOption.entries.firstOrNull { it.name == stored } }
            ?: DownloadSortOption.NewestFirst
        val payload = DownloadsStorage.loadPayload().orEmpty().trim()
        if (payload.isEmpty()) {
            _uiState.value = DownloadsUiState()
            notifyLiveStatusPlatform()
            return
        }

        var shouldPersistNormalized = false
        val normalized = DownloadsCodec.decodeItems(payload)
            .map { item ->
                val statusNormalized = DownloadsPlatformDownloader.restoreItem(item)

                val localUriNormalized = normalizeCompletedLocalFileUri(statusNormalized)
                if (localUriNormalized != item) {
                    shouldPersistNormalized = true
                }
                localUriNormalized
            }

        _uiState.value = DownloadsUiState(normalized)
        notifyLiveStatusPlatform()
        if (shouldPersistNormalized) {
            persist()
        }
        applyWifiOnlyPolicy()
        _uiState.value.items
            .filter { it.status == DownloadStatus.Downloading && it.id !in activeHandles }
            .forEach(::startDownload)
    }

    private fun ensureNetworkMonitorStarted() {
        if (networkMonitorStarted) return
        networkMonitorStarted = true
        NetworkConnectionMonitor.ensureStarted()
        networkScope.launch {
            NetworkConnectionMonitor.connectionType.collect { type ->
                handleConnectionTypeChanged(type)
            }
        }
    }

    private fun handleConnectionTypeChanged(type: NetworkConnectionType) {
        if (!hasLoaded) return
        val wifiOnly = _wifiOnlyEnabled.value
        when {
            wifiOnly && type == NetworkConnectionType.Cellular -> pauseActiveDownloadsForWifi()
            type == NetworkConnectionType.Offline -> Unit
            else -> resumeDownloadsWaitingForWifi()
        }
    }

    private fun applyWifiOnlyPolicy() {
        if (!hasLoaded) return
        val type = NetworkConnectionMonitor.connectionType.value
        when {
            shouldWaitForWifiDownload(_wifiOnlyEnabled.value, type) -> pauseActiveDownloadsForWifi()
            type == NetworkConnectionType.Offline -> Unit
            else -> resumeDownloadsWaitingForWifi()
        }
    }

    private fun shouldWaitForWifi(): Boolean =
        shouldWaitForWifiDownload(
            wifiOnlyEnabled = _wifiOnlyEnabled.value,
            connectionType = NetworkConnectionMonitor.connectionType.value,
        )

    private fun pauseActiveDownloadsForWifi() {
        ensureLoaded()
        val downloadingIds = _uiState.value.items
            .filter { it.status == DownloadStatus.Downloading }
            .map { it.id }
        downloadingIds.forEach { downloadId ->
            mutateItem(downloadId) { current ->
                if (current.status != DownloadStatus.Downloading) {
                    current
                } else {
                    current.copy(
                        status = DownloadStatus.Paused,
                        pausedByBackground = false,
                        pausedForWifi = true,
                        updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                        errorMessage = null,
                    )
                }
            }
            activeHandles.remove(downloadId)?.cancel()
        }
    }

    private fun resumeDownloadsWaitingForWifi() {
        if (!hasLoaded) return
        val waitingIds = _uiState.value.items
            .filter { item -> item.status == DownloadStatus.Paused && item.pausedForWifi }
            .map { item -> item.id }
        waitingIds.forEach(::resumeDownload)
    }

    private fun startDownload(item: DownloadItem) {
        val request = DownloadPlatformRequest(item)

        val handle = DownloadsPlatformDownloader.start(
            request = request,
            onProgress = { downloadedBytes, totalBytes ->
                val now = DownloadsClock.nowEpochMs()
                val shouldWrite =
                    now - (lastProgressPersistAtMs[item.id] ?: 0L) >= ProgressPersistIntervalMs
                if (shouldWrite) lastProgressPersistAtMs[item.id] = now
                mutateItem(item.id, persist = shouldWrite) { current ->
                    if (current.status != DownloadStatus.Downloading) {
                        current
                    } else {
                        current.copy(
                            downloadedBytes = downloadedBytes.coerceAtLeast(0L),
                            totalBytes = totalBytes?.takeIf { it > 0L },
                            updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                            errorMessage = null,
                        )
                    }
                }
            },
            onSuccess = { localFileUri, totalBytes ->
                activeHandles.remove(item.id)
                mutateItem(item.id) { current ->
                    if (current.status != DownloadStatus.Downloading) return@mutateItem current
                    current.copy(
                        status = DownloadStatus.Completed,
                        localFileUri = localFileUri,
                        downloadedBytes = if (totalBytes != null && totalBytes > 0L) {
                            totalBytes
                        } else {
                            current.downloadedBytes
                        },
                        totalBytes = totalBytes?.takeIf { it > 0L } ?: current.totalBytes,
                        errorMessage = null,
                        updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                    )
                }
            },
            onFailure = { message ->
                activeHandles.remove(item.id)
                mutateItem(item.id) { current ->
                    if (current.status != DownloadStatus.Downloading) {
                        current
                    } else {
                        current.copy(
                            status = DownloadStatus.Failed,
                            errorMessage = message.ifBlank {
                                localizedUiText("Download failed") { getString(Res.string.download_failed) }
                            },
                            updatedAtEpochMs = DownloadsClock.nowEpochMs(),
                        )
                    }
                }
            },
            onPaused = {
                activeHandles.remove(item.id)
                mutateItem(item.id) { current ->
                    if (current.status != DownloadStatus.Downloading) return@mutateItem current
                    current.copy(status = DownloadStatus.Paused, errorMessage = null)
                }
            },
        )

        activeHandles[item.id] = handle
    }

    private fun mutateItem(
        downloadId: String,
        persist: Boolean = true,
        transform: (DownloadItem) -> DownloadItem,
    ) {
        var changed = false
        val updated = _uiState.value.items.map { item ->
            if (item.id == downloadId) {
                changed = true
                transform(item)
            } else {
                item
            }
        }

        if (changed) {
            publish(updated, notifyPlatform = persist)
            if (persist) persist()
        }
    }

    private fun replaceItem(item: DownloadItem) {
        val updated = _uiState.value.items.map { existing ->
            if (existing.id == item.id) item else existing
        }
        publish(updated)
    }

    private fun publish(items: List<DownloadItem>, notifyPlatform: Boolean = true) {
        val previousStatuses = _uiState.value.items.associate { it.id to it.status }
        val newlyCompleted = items.filter { item ->
            item.status == DownloadStatus.Completed &&
                previousStatuses[item.id].let { status -> status != null && status != DownloadStatus.Completed }
        }
        if (newlyCompleted.isNotEmpty()) {
            _hasUnseenCompleted.value = true
            notifyCompletedDownloadsInBackground(newlyCompleted)
        }
        _uiState.value = DownloadsUiState(
            items = items,
        )
        if (notifyPlatform) notifyLiveStatusPlatform()
    }

    private fun notifyCompletedDownloadsInBackground(items: List<DownloadItem>) {
        if (!shouldNotifyDownloadCompleted(_notifyOnCompleteEnabled.value, AppForegroundMonitor.isInBackground())) {
            return
        }
        notificationScope.launch {
            val authorized = runCatchingCancellable {
                EpisodeReleaseNotificationPlatform.notificationsAuthorized()
            }.getOrDefault(false)
            if (!authorized) return@launch

            val completedLabel = runCatchingCancellable {
                getString(Res.string.downloads_completed_notification_body)
            }.getOrDefault("Download completed")

            items.forEach { item ->
                val episodeCode = if (item.isEpisode) {
                    localizedSeasonEpisodeCode(item.seasonNumber, item.episodeNumber)
                } else {
                    null
                }
                val body = if (!episodeCode.isNullOrBlank()) {
                    runCatchingCancellable {
                        getString(Res.string.downloads_completed_notification_episode_body, episodeCode)
                    }.getOrElse { "$episodeCode • $completedLabel" }
                } else {
                    completedLabel
                }
                runCatchingCancellable {
                    EpisodeReleaseNotificationPlatform.showImmediateNotification(
                        EpisodeReleaseNotificationRequest(
                            requestId = "download-complete-${item.id}-${item.updatedAtEpochMs}",
                            notificationTitle = downloadCompletionNotificationTitle(
                                title = item.title,
                                episodeTitle = item.episodeTitle,
                                fileName = item.fileName,
                            ),
                            notificationBody = body,
                            releaseDateIso = CurrentDateProvider.todayIsoDate(),
                            deepLinkUrl = buildDownloadsDeepLinkUrl(),
                            backdropUrl = null,
                        ),
                    )
                }
            }
        }
    }

    private fun notifyLiveStatusPlatform() {
        runCatching {
            DownloadsLiveStatusPlatform.onItemsChanged(_uiState.value.items)
        }
    }

    private fun persist() {
        DownloadsStorage.savePayload(
            DownloadsCodec.encodeItems(_uiState.value.items),
        )
    }

    private fun nextDownloadId(nowEpochMs: Long): String {
        nextDownloadOrdinal += 1L
        return buildString {
            append(nowEpochMs.toString(36))
            append('_')
            append(nextDownloadOrdinal.toString(36))
        }
    }

    private fun normalizeCompletedLocalFileUri(item: DownloadItem): DownloadItem {
        if (item.status != DownloadStatus.Completed) return item
        val resolvedUri = DownloadsPlatformDownloader.resolveLocalFileUri(
            localFileUri = item.localFileUri,
            destinationFileName = item.fileName,
        ) ?: return item
        return if (resolvedUri != item.localFileUri) {
            item.copy(localFileUri = resolvedUri)
        } else {
            item
        }
    }

    private fun DownloadItem.hasPlayableLocalFile(): Boolean =
        status == DownloadStatus.Completed &&
            DownloadsPlatformDownloader.resolveLocalFileUri(
                localFileUri = localFileUri,
                destinationFileName = fileName,
            ) != null
}

@Serializable
private data class StoredDownloadsPayload(
    val items: List<DownloadItem> = emptyList(),
)

private object DownloadsCodec {
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }

    fun decodeItems(payload: String): List<DownloadItem> =
        runCatching {
            json.decodeFromString<StoredDownloadsPayload>(payload).items
        }.getOrDefault(emptyList())

    fun encodeItems(items: Collection<DownloadItem>): String =
        json.encodeToString(
            StoredDownloadsPayload(
                items = items.toList(),
            ),
        )
}

private fun sanitizeRequestHeaders(headers: Map<String, String>?): Map<String, String> =
    headers
        .orEmpty()
        .mapNotNull { (key, value) ->
            val normalizedKey = key.trim()
            val normalizedValue = value.trim()
            if (
                normalizedKey.isBlank() ||
                normalizedValue.isBlank() ||
                normalizedKey.equals("Accept-Encoding", ignoreCase = true) ||
                normalizedKey.equals("Range", ignoreCase = true)
            ) {
                null
            } else {
                normalizedKey to normalizedValue
            }
        }
        .toMap()

private fun sanitizeResponseHeaders(headers: Map<String, String>?): Map<String, String> =
    headers
        .orEmpty()
        .mapNotNull { (key, value) ->
            val normalizedKey = key.trim()
            val normalizedValue = value.trim()
            if (normalizedKey.isBlank() || normalizedValue.isBlank()) {
                null
            } else {
                normalizedKey to normalizedValue
            }
        }
        .toMap()

private fun buildLogicalKey(
    parentMetaId: String,
    seasonNumber: Int?,
    episodeNumber: Int?,
): String = if (seasonNumber != null && episodeNumber != null) {
    "${parentMetaId.trim()}|$seasonNumber|$episodeNumber"
} else {
    "${parentMetaId.trim()}|movie"
}

private fun buildFileName(
    title: String,
    seasonNumber: Int?,
    episodeNumber: Int?,
    episodeTitle: String?,
    fallbackTitle: String,
    sourceUrl: String,
    downloadId: String,
): String {
    val baseTitle = if (seasonNumber != null && episodeNumber != null) {
        buildString {
            append(title)
            append(" S")
            append(seasonNumber.toString().padStart(2, '0'))
            append('E')
            append(episodeNumber.toString().padStart(2, '0'))
            if (!episodeTitle.isNullOrBlank()) {
                append(' ')
                append(episodeTitle)
            }
        }
    } else {
        title.ifBlank { fallbackTitle }
    }

    val extension = sourceUrl.fileExtensionFromUrl()
    return buildString {
        append(baseTitle.sanitizeFileName().ifBlank { "download" }.take(92))
        append('_')
        append(downloadId)
        append('.')
        append(extension)
    }
}

private fun String.sanitizeFileName(): String =
    trim().replace(Regex("[^A-Za-z0-9._ -]"), "_")

private fun String.fileExtensionFromUrl(): String {
    val withoutQuery = substringBefore('?').substringBefore('#')
    val suffix = withoutQuery.substringAfterLast('.', missingDelimiterValue = "")
        .lowercase()
        .trim()

    return if (suffix.length in 2..5 && suffix.all { it.isLetterOrDigit() }) {
        suffix
    } else {
        "mp4"
    }
}

private fun String.isSupportedDownloadUrl(): Boolean {
    val normalized = trim().lowercase()
    if (normalized.startsWith("magnet:")) return false
    if (normalized.endsWith(".m3u8") || normalized.contains(".m3u8?")) return false
    if (normalized.endsWith(".mpd") || normalized.contains(".mpd?")) return false
    if (normalized.endsWith(".torrent") || normalized.contains(".torrent?")) return false
    return normalized.startsWith("http://") || normalized.startsWith("https://")
}
