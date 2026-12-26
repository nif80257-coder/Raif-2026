package com.nuvio.app.features.downloads

/** What the Downloads header's single download control does when it is tapped. */
internal enum class DownloadsBulkAction {
    PauseAll,
    ResumeAll,
}

/** What the header control shows and does for the rows as they are now. */
internal data class DownloadsBulkControlState(
    val action: DownloadsBulkAction,
    val pausedCount: Int,
)

/**
 * The single control across every download, or null when it has nothing to do.
 *
 * While any download is running it pauses them all; once nothing runs and rows sit paused by the
 * viewer it brings those back. A row waiting for Wi-Fi is paused by the network rule instead of the
 * viewer, so it is never counted among the paused rows and this control never resumes it — it keeps
 * waiting. Completed and failed rows take no part in either action.
 */
internal fun bulkDownloadControl(items: List<DownloadItem>): DownloadsBulkControlState? {
    val downloadingCount = items.count { it.status == DownloadStatus.Downloading }
    val pausedCount = items.count { it.isPausedByViewer() }
    return when {
        downloadingCount > 0 -> DownloadsBulkControlState(
            action = DownloadsBulkAction.PauseAll,
            pausedCount = pausedCount,
        )
        pausedCount > 0 -> DownloadsBulkControlState(
            action = DownloadsBulkAction.ResumeAll,
            pausedCount = pausedCount,
        )
        else -> null
    }
}

/** The rows the pause-all control stops: every running download and nothing else. */
internal fun downloadIdsToPause(items: List<DownloadItem>): List<String> =
    items.filter { it.status == DownloadStatus.Downloading }.map { it.id }

/** The rows the resume-all control restarts: those the viewer paused, never those waiting for Wi-Fi. */
internal fun downloadIdsToResume(items: List<DownloadItem>): List<String> =
    items.filter { it.isPausedByViewer() }.map { it.id }

private fun DownloadItem.isPausedByViewer(): Boolean =
    status == DownloadStatus.Paused && !pausedForWifi && !pausedByBackground
