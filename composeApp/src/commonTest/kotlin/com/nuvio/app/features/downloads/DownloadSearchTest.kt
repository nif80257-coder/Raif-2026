package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class DownloadSearchTest {
    private val movie = download(id = "movie", title = "Dune", status = DownloadStatus.Completed)
    private val episodeOne = download(
        id = "ep1",
        title = "The Show",
        status = DownloadStatus.Completed,
        season = 1,
        episode = 2,
        episodeTitle = "The Pilot",
    )
    private val episodeTwo = download(
        id = "ep2",
        title = "The Show",
        status = DownloadStatus.Completed,
        season = 2,
        episode = 12,
        episodeTitle = "Finale",
    )
    private val active = download(
        id = "active",
        title = "Running Film",
        status = DownloadStatus.Downloading,
    )
    private val items = listOf(movie, episodeOne, episodeTwo, active)

    @Test
    fun blankQueryKeepsEveryDownload() {
        assertEquals(items, filterDownloadedItems(items, ""))
        assertEquals(items, filterDownloadedItems(items, "   "))
    }

    @Test
    fun rowsMatchByTitleAndEpisodeTitle() {
        assertEquals(listOf(movie), filterDownloadedItems(items, "dune"))
        assertEquals(listOf(episodeOne), filterDownloadedItems(items, "pilot"))
        assertEquals(listOf(active), filterDownloadedItems(items, "running"))
        assertEquals(listOf(episodeOne, episodeTwo), filterDownloadedItems(items, "show"))
    }

    @Test
    fun episodesMatchTheirEpisodeNumberInTheUsualForms() {
        assertEquals(listOf(episodeOne), filterDownloadedItems(items, "S01E02"))
        assertEquals(listOf(episodeOne), filterDownloadedItems(items, "1x2"))
        assertEquals(listOf(episodeOne), filterDownloadedItems(items, "E02"))
        assertEquals(listOf(episodeTwo), filterDownloadedItems(items, "S02E12"))
        assertEquals(listOf(episodeTwo), filterDownloadedItems(items, "season 2 episode 12"))
    }

    @Test
    fun arabicTitlesMatchAFoldedQuery() {
        val arabic = download(id = "ar", title = "أنا الحق", status = DownloadStatus.Completed)

        assertEquals(listOf(arabic), filterDownloadedItems(listOf(arabic), "انا"))
    }

    @Test
    fun aQueryWithNoMatchReturnsNothing() {
        assertTrue(filterDownloadedItems(items, "nothing here").isEmpty())
    }

    private fun download(
        id: String,
        title: String,
        status: DownloadStatus,
        season: Int? = null,
        episode: Int? = null,
        episodeTitle: String? = null,
    ) = DownloadItem(
        id = id,
        contentType = if (season != null) "series" else "movie",
        parentMetaId = "tt1",
        parentMetaType = if (season != null) "series" else "movie",
        videoId = "tt1",
        title = title,
        seasonNumber = season,
        episodeNumber = episode,
        episodeTitle = episodeTitle,
        streamTitle = "Stream",
        providerName = "Provider",
        sourceUrl = "https://example.org/$id.mp4",
        fileName = "$id.mp4",
        status = status,
        createdAtEpochMs = 1L,
        updatedAtEpochMs = 1L,
    )
}
