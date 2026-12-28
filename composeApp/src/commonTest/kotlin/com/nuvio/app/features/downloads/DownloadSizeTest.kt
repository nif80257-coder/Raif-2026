package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertEquals

class DownloadSizeTest {
    @Test
    fun completedSizeUsesTheTotalWhenKnown() {
        val item = item(id = "a", downloadedBytes = 400L, totalBytes = 1_000L)
        assertEquals(1_000L, item.fileSizeBytes)
    }

    @Test
    fun completedSizeFallsBackToTheDownloadedBytes() {
        assertEquals(400L, item(id = "a", downloadedBytes = 400L, totalBytes = null).fileSizeBytes)
        assertEquals(400L, item(id = "a", downloadedBytes = 400L, totalBytes = 0L).fileSizeBytes)
    }

    @Test
    fun seriesTotalSumsEveryEpisodeSize() {
        val episodes = listOf(
            item(id = "e1", downloadedBytes = 300L, totalBytes = 1_000L, episode = 1),
            item(id = "e2", downloadedBytes = 600L, totalBytes = null, episode = 2),
        )
        assertEquals(1_600L, totalDownloadBytes(episodes))
    }

    private fun item(
        id: String,
        downloadedBytes: Long,
        totalBytes: Long?,
        episode: Int? = null,
    ) = DownloadItem(
        id = id,
        contentType = if (episode != null) "series" else "movie",
        parentMetaId = "tt1",
        parentMetaType = if (episode != null) "series" else "movie",
        videoId = "tt1",
        title = "Show",
        seasonNumber = episode?.let { 1 },
        episodeNumber = episode,
        streamTitle = "Stream",
        providerName = "Provider",
        sourceUrl = "https://example.org/$id.mp4",
        fileName = "$id.mp4",
        status = DownloadStatus.Completed,
        downloadedBytes = downloadedBytes,
        totalBytes = totalBytes,
        createdAtEpochMs = 1L,
        updatedAtEpochMs = 1L,
    )
}
