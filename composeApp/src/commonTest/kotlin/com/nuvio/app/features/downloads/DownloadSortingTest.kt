package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertEquals

class DownloadSortingTest {
    private val newMovie = movie(id = "new", title = "Zeta", createdAt = 300L)
    private val midMovie = movie(id = "mid", title = "alpha", createdAt = 200L)
    private val oldMovie = movie(id = "old", title = "Beta", createdAt = 100L)

    @Test
    fun moviesFollowTheChosenOrder() {
        val movies = listOf(newMovie, oldMovie, midMovie)

        assertEquals(
            listOf("new", "mid", "old"),
            sortDownloadMovies(movies, DownloadSortOption.NewestFirst).map { it.id },
        )
        assertEquals(
            listOf("old", "mid", "new"),
            sortDownloadMovies(movies, DownloadSortOption.OldestFirst).map { it.id },
        )
        assertEquals(
            listOf("mid", "old", "new"),
            sortDownloadMovies(movies, DownloadSortOption.TitleAZ).map { it.id },
        )
    }

    @Test
    fun showsFollowTheChosenOrderByTheirEpisodes() {
        val showA = show(
            id = "showA",
            title = "Alpha Show",
            episodes = listOf(
                episode("a1", createdAt = 100L),
                episode("a2", createdAt = 500L),
            ),
        )
        val showB = show(
            id = "showB",
            title = "Beta Show",
            episodes = listOf(
                episode("b1", createdAt = 200L),
                episode("b2", createdAt = 300L),
            ),
        )
        val shows = listOf(showB, showA)

        assertEquals(
            listOf("showA", "showB"),
            sortDownloadShows(shows, DownloadSortOption.NewestFirst).map { (item, _) -> item.parentMetaId },
        )
        assertEquals(
            listOf("showA", "showB"),
            sortDownloadShows(shows, DownloadSortOption.OldestFirst).map { (item, _) -> item.parentMetaId },
        )
        assertEquals(
            listOf("showA", "showB"),
            sortDownloadShows(shows, DownloadSortOption.TitleAZ).map { (item, _) -> item.parentMetaId },
        )

        // The episodes inside a show row keep the order the group was built with.
        assertEquals(
            listOf("a1", "a2"),
            sortDownloadShows(shows, DownloadSortOption.NewestFirst)
                .first { (item, _) -> item.parentMetaId == "showA" }
                .second
                .map { it.id },
        )
    }

    @Test
    fun oldestFirstPutsTheEarlierStartedShowOnTop() {
        val laterStarted = show(
            id = "later",
            title = "Later",
            episodes = listOf(episode("l1", createdAt = 400L), episode("l2", createdAt = 900L)),
        )
        val earlierStarted = show(
            id = "earlier",
            title = "Earlier",
            episodes = listOf(episode("e1", createdAt = 100L), episode("e2", createdAt = 800L)),
        )
        val shows = listOf(laterStarted, earlierStarted)

        assertEquals(
            listOf("earlier", "later"),
            sortDownloadShows(shows, DownloadSortOption.OldestFirst).map { (item, _) -> item.parentMetaId },
        )
        assertEquals(
            listOf("later", "earlier"),
            sortDownloadShows(shows, DownloadSortOption.NewestFirst).map { (item, _) -> item.parentMetaId },
        )
    }

    private fun movie(id: String, title: String, createdAt: Long) = item(
        id = id,
        title = title,
        createdAt = createdAt,
    )

    private fun episode(id: String, createdAt: Long) = item(
        id = id,
        title = "Show",
        createdAt = createdAt,
        season = 1,
        episode = 1,
    )

    private fun show(id: String, title: String, episodes: List<DownloadItem>): Pair<DownloadItem, List<DownloadItem>> {
        val first = episodes.first().copy(parentMetaId = id, title = title)
        return first to episodes.map { it.copy(parentMetaId = id, title = title) }
    }

    private fun item(
        id: String,
        title: String,
        createdAt: Long,
        season: Int? = null,
        episode: Int? = null,
    ) = DownloadItem(
        id = id,
        contentType = if (season != null) "series" else "movie",
        parentMetaId = "tt1",
        parentMetaType = if (season != null) "series" else "movie",
        videoId = "tt1",
        title = title,
        seasonNumber = season,
        episodeNumber = episode,
        streamTitle = "Stream",
        providerName = "Provider",
        sourceUrl = "https://example.org/$id.mp4",
        fileName = "$id.mp4",
        status = DownloadStatus.Completed,
        createdAtEpochMs = createdAt,
        updatedAtEpochMs = createdAt,
    )
}
