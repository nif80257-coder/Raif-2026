package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class DownloadBulkActionsTest {
    @Test
    fun nothingToControlWithoutRunningOrPausedRows() {
        assertNull(bulkDownloadControl(emptyList()))
        assertNull(
            bulkDownloadControl(
                listOf(
                    download(id = "done", status = DownloadStatus.Completed),
                    download(id = "failed", status = DownloadStatus.Failed),
                    download(id = "wifi", status = DownloadStatus.Paused, pausedForWifi = true),
                ),
            ),
        )
    }

    @Test
    fun anyRunningRowPausesEveryRunningRowAndCountsOnlyViewerPauses() {
        val items = listOf(
            download(id = "a", status = DownloadStatus.Downloading),
            download(id = "b", status = DownloadStatus.Downloading),
            download(id = "c", status = DownloadStatus.Paused),
            download(id = "d", status = DownloadStatus.Paused, pausedForWifi = true),
            download(id = "e", status = DownloadStatus.Completed),
        )

        val control = bulkDownloadControl(items)

        assertEquals(DownloadsBulkControlState(DownloadsBulkAction.PauseAll, pausedCount = 1), control)
        assertEquals(listOf("a", "b"), downloadIdsToPause(items))
    }

    @Test
    fun pausedRowsResumeOnlyWhenNothingIsRunning() {
        val items = listOf(
            download(id = "a", status = DownloadStatus.Paused),
            download(id = "b", status = DownloadStatus.Paused),
            download(id = "c", status = DownloadStatus.Paused, pausedForWifi = true),
            download(id = "d", status = DownloadStatus.Paused, pausedByBackground = true),
            download(id = "e", status = DownloadStatus.Failed),
        )

        val control = bulkDownloadControl(items)

        assertEquals(DownloadsBulkControlState(DownloadsBulkAction.ResumeAll, pausedCount = 2), control)
        assertEquals(listOf("a", "b"), downloadIdsToResume(items))
    }

    @Test
    fun waitingForWifiRowsAreNeitherPausedNorResumedByTheControl() {
        val waiting = download(id = "wifi", status = DownloadStatus.Paused, pausedForWifi = true)
        val running = download(id = "run", status = DownloadStatus.Downloading)

        assertEquals(emptyList(), downloadIdsToPause(listOf(waiting)))
        assertEquals(emptyList(), downloadIdsToResume(listOf(waiting)))
        assertEquals(DownloadsBulkAction.PauseAll, bulkDownloadControl(listOf(running, waiting))?.action)
        assertEquals(0, bulkDownloadControl(listOf(running, waiting))?.pausedCount)
    }

    private fun download(
        id: String,
        status: DownloadStatus,
        pausedForWifi: Boolean = false,
        pausedByBackground: Boolean = false,
    ) = DownloadItem(
        id = id,
        contentType = "movie",
        parentMetaId = "tt1",
        parentMetaType = "movie",
        videoId = "tt1",
        title = "Title $id",
        streamTitle = "Stream",
        providerName = "Provider",
        sourceUrl = "https://example.org/$id.mp4",
        fileName = "$id.mp4",
        status = status,
        pausedByBackground = pausedByBackground,
        pausedForWifi = pausedForWifi,
        createdAtEpochMs = 1L,
        updatedAtEpochMs = 1L,
    )
}
