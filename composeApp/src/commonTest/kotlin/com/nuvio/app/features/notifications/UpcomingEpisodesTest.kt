package com.nuvio.app.features.notifications

import com.nuvio.app.features.library.LibraryItem
import kotlin.test.Test
import kotlin.test.assertEquals

class UpcomingEpisodesTest {
    private fun show(id: String, name: String) = LibraryItem(
        id = id,
        type = "series",
        name = name,
        savedAtEpochMs = 0L,
    )

    private fun episode(
        show: LibraryItem,
        season: Int,
        episode: Int,
        date: String,
    ) = UpcomingEpisode(
        series = show,
        episodeId = "${show.id}-$season-$episode",
        seasonNumber = season,
        episodeNumber = episode,
        episodeTitle = null,
        releaseDateIso = date,
    )

    @Test
    fun episodesAreSortedByDateThenShow() {
        val b = show("tt2", "Beta")
        val a = show("tt1", "Alpha")
        val sorted = sortedUpcomingEpisodes(
            listOf(
                episode(b, 1, 2, "2027-01-02"),
                episode(a, 1, 2, "2027-01-01"),
                episode(a, 1, 1, "2027-01-02"),
            ),
        )

        assertEquals(
            listOf("2027-01-01", "2027-01-02", "2027-01-02"),
            sorted.map { it.releaseDateIso },
        )
        assertEquals(listOf("Alpha", "Alpha", "Beta"), sorted.map { it.series.name })
    }

    @Test
    fun episodesAreGroupedUnderTheirDayNearestFirst() {
        val show = show("tt1", "Alpha")
        val groups = groupUpcomingEpisodesByDate(
            listOf(
                episode(show, 1, 2, "2027-01-05"),
                episode(show, 1, 1, "2027-01-01"),
            ),
        )

        assertEquals(listOf("2027-01-01", "2027-01-05"), groups.map { (date, _) -> date })
        assertEquals(listOf(1, 2), groups.flatMap { (_, items) -> items }.map { it.episodeNumber })
    }
}
