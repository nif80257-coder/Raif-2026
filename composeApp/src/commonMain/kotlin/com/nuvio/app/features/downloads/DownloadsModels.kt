package com.nuvio.app.features.downloads

import com.nuvio.app.core.i18n.localizedUiText
import com.nuvio.app.features.player.SubtitleAddonRequest
import com.nuvio.app.features.streams.StreamSubtitle
import kotlinx.serialization.Serializable
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.downloads_enqueue_missing_url
import nuvio.composeapp.generated.resources.downloads_enqueue_replaced
import nuvio.composeapp.generated.resources.downloads_enqueue_started
import nuvio.composeapp.generated.resources.downloads_enqueue_unsupported_format
import org.jetbrains.compose.resources.getString

@Serializable
enum class DownloadStatus {
    Downloading,
    Paused,
    Completed,
    Failed,
}

@Serializable
data class DownloadItem(
    val id: String,
    val contentType: String,
    val parentMetaId: String,
    val parentMetaType: String,
    val videoId: String,
    val title: String,
    val logo: String? = null,
    val poster: String? = null,
    val background: String? = null,
    val seasonNumber: Int? = null,
    val episodeNumber: Int? = null,
    val episodeTitle: String? = null,
    val episodeThumbnail: String? = null,
    val streamTitle: String,
    val streamSubtitle: String? = null,
    val providerName: String,
    val providerAddonId: String? = null,
    val sourceUrl: String,
    val sourceHeaders: Map<String, String> = emptyMap(),
    val sourceResponseHeaders: Map<String, String> = emptyMap(),
    val subtitleRequests: List<SubtitleAddonRequest> = emptyList(),
    val sourceSubtitles: List<StreamSubtitle> = emptyList(),
    val localFileUri: String? = null,
    val fileName: String,
    val status: DownloadStatus,
    /**
     * True while the reason this row is paused is the background transition, not the viewer.
     *
     * The pause is written with the row rather than kept in memory: iOS suspends and often kills an
     * app that is left in the background, so a marker held in a field would be gone by the time the
     * app comes back, and the row would stay paused with nobody to resume it. Coming back to the
     * foreground resumes only the rows that carry this flag; a pause the viewer asked for stays.
     */
    val pausedByBackground: Boolean = false,
    /** True while the row waits for Wi-Fi because Wi-Fi-only downloads are on. */
    val pausedForWifi: Boolean = false,
    val downloadedBytes: Long = 0L,
    val totalBytes: Long? = null,
    val errorMessage: String? = null,
    val createdAtEpochMs: Long,
    val updatedAtEpochMs: Long,
) {
    val isEpisode: Boolean
        get() = seasonNumber != null && episodeNumber != null

    val isPlayable: Boolean
        get() = status == DownloadStatus.Completed && !localFileUri.isNullOrBlank()

    val isWaitingForWifi: Boolean
        get() = status == DownloadStatus.Paused && pausedForWifi

    val displaySubtitle: String
        get() = episodeTitle.orEmpty()

    val progressFraction: Float
        get() {
            val total = totalBytes?.takeIf { it > 0L } ?: return 0f
            return (downloadedBytes.toDouble() / total.toDouble())
                .toFloat()
                .coerceIn(0f, 1f)
        }

    /** The finished file's size, or the bytes written so far when the host gave no length. */
    val fileSizeBytes: Long
        get() = totalBytes?.takeIf { it > 0L } ?: downloadedBytes

    val logicalContentKey: String
        get() = if (isEpisode) {
            "${parentMetaId.trim()}|${seasonNumber ?: -1}|${episodeNumber ?: -1}"
        } else {
            "${parentMetaId.trim()}|movie"
        }
}

data class DownloadsUiState(
    val items: List<DownloadItem> = emptyList(),
) {
    val activeItems: List<DownloadItem>
        get() = items.filter { it.status != DownloadStatus.Completed }

    val completedItems: List<DownloadItem>
        get() = items.filter { it.status == DownloadStatus.Completed }
}

enum class DownloadEnqueueResult {
    Started,
    Replaced,
    MissingUrl,
    UnsupportedFormat;

    fun toastMessage(): String = when (this) {
        Started -> localizedUiText("Download started") { getString(Res.string.downloads_enqueue_started) }
        Replaced -> localizedUiText("Replaced previous download") {
            getString(Res.string.downloads_enqueue_replaced)
        }
        MissingUrl -> localizedUiText("No direct stream link available") {
            getString(Res.string.downloads_enqueue_missing_url)
        }
        UnsupportedFormat -> localizedUiText("Unsupported stream format for downloads") {
            getString(Res.string.downloads_enqueue_unsupported_format)
        }
    }
}

internal fun totalDownloadBytes(items: List<DownloadItem>): Long =
    items.sumOf { item -> item.fileSizeBytes }

internal fun List<DownloadItem>.sortedForSeriesDownloads(): List<DownloadItem> =
    sortedWith(downloadSeriesEpisodeComparator)

internal val downloadSeriesEpisodeComparator: Comparator<DownloadItem> =
    compareBy<DownloadItem> { it.seasonNumber ?: Int.MAX_VALUE }
        .thenBy { it.episodeNumber ?: Int.MAX_VALUE }
        .thenBy { it.episodeTitle?.trim().orEmpty().lowercase() }
        .thenBy { it.title.trim().lowercase() }
        .thenBy { it.id }
