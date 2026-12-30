package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class DownloadWatchedActionTest {

    @Test
    fun downloadedEpisodeBuildsAnEpisodeWatchedItem() {
        val item = downloadItem(season = 2, episode = 3)

        val watchedItem = item.toWatchedItem()

        assertEquals("tt200", watchedItem.id)
        assertEquals("series", watchedItem.type)
        assertEquals("Pilot", watchedItem.name)
        assertEquals(2, watchedItem.season)
        assertEquals(3, watchedItem.episode)
        assertEquals("tt200:2:3", watchedItem.videoId)
    }

    @Test
    fun downloadedMovieBuildsAMovieWatchedItem() {
        val item = downloadItem(season = null, episode = null, title = "Arrival")

        val watchedItem = item.toWatchedItem()

        assertEquals("tt200", watchedItem.id)
        assertEquals("movie", watchedItem.type)
        assertEquals("Arrival", watchedItem.name)
        assertNull(watchedItem.season)
        assertNull(watchedItem.episode)
        assertEquals("tt200", watchedItem.videoId)
    }

    private fun downloadItem(
        season: Int?,
        episode: Int?,
        title: String = "Show",
    ) = DownloadItem(
        id = "d1",
        contentType = if (season != null) "series" else "movie",
        parentMetaId = "tt200",
        parentMetaType = if (season != null) "series" else "movie",
        videoId = if (season != null && episode != null) "tt200:$season:$episode" else "tt200",
        title = title,
        episodeTitle = if (season != null) "Pilot" else null,
        seasonNumber = season,
        episodeNumber = episode,
        streamTitle = "Stream",
        providerName = "Provider",
        sourceUrl = "https://example.org/video.mp4",
        fileName = "video.mp4",
        status = DownloadStatus.Completed,
        createdAtEpochMs = 1L,
        updatedAtEpochMs = 1L,
    )
}
