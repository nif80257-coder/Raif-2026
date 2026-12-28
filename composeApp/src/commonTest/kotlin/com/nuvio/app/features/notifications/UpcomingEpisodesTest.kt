package com.nuvio.app.features.notifications

import com.nuvio.app.features.library.LibraryItem
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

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

    @Test
    fun newEpisodesAreThoseReleasingAfterTheNewestSeenDate() {
        val show = show("tt1", "Alpha")
        val items = listOf(
            episode(show, 1, 1, "2027-01-01"),
            episode(show, 1, 2, "2027-01-05"),
            episode(show, 1, 3, "2027-01-09"),
        )

        assertEquals(2, newUpcomingEpisodeCount(items, "2027-01-01"))
        assertEquals(0, newUpcomingEpisodeCount(items, "2027-01-09"))
        assertEquals(3, newUpcomingEpisodeCount(items, seenReleaseDateIso = null))
        assertEquals("2027-01-09", newestUpcomingReleaseDateIso(items))
        assertNull(newestUpcomingReleaseDateIso(emptyList()))
    }

    @Test
    fun theNewEpisodeCountStopsAtTheBadgeLimit() {
        val show = show("tt1", "Alpha")
        val items = (1..120).map { index ->
            episode(show, 1, index, "2027-02-01")
        }

        assertEquals(MaxUpcomingNewEpisodesBadge, newUpcomingEpisodeCount(items, "2027-01-01"))
    }

    @Test
    fun episodesAreGroupedOncePerShowSoonestFirst() {
        val alpha = show("tt1", "Alpha")
        val beta = show("tt2", "Beta")
        val groups = groupUpcomingEpisodesByShow(
            listOf(
                episode(beta, 1, 2, "2027-01-04"),
                episode(alpha, 1, 2, "2027-01-05"),
                episode(alpha, 1, 1, "2027-01-02"),
                episode(beta, 1, 1, "2027-01-03"),
            ),
        )

        assertEquals(listOf("Alpha", "Beta"), groups.map { it.series.name })
        assertEquals(listOf("2027-01-02", "2027-01-05"), groups[0].episodes.map { it.releaseDateIso })
        assertEquals(listOf("2027-01-03", "2027-01-04"), groups[1].episodes.map { it.releaseDateIso })
        assertEquals(4, groups.sumOf { it.episodes.size })
    }

    @Test
    fun showsStartingOnTheSameDayAreOrderedByName() {
        val zeta = show("tt3", "Zeta")
        val alpha = show("tt1", "Alpha")
        val groups = groupUpcomingEpisodesByShow(
            listOf(
                episode(zeta, 1, 1, "2027-01-02"),
                episode(alpha, 1, 1, "2027-01-02"),
            ),
        )

        assertEquals(listOf("Alpha", "Zeta"), groups.map { it.series.name })
    }

    @Test
    fun theStoredGroupingFallsBackToNearestFirst() {
        assertEquals(UpcomingEpisodeGrouping.SHOW, upcomingEpisodeGroupingFromStored("show"))
        assertEquals(UpcomingEpisodeGrouping.DATE, upcomingEpisodeGroupingFromStored("date"))
        assertEquals(UpcomingEpisodeGrouping.DATE, upcomingEpisodeGroupingFromStored(null))
        assertEquals(UpcomingEpisodeGrouping.DATE, upcomingEpisodeGroupingFromStored("unknown"))
    }

    @Test
    fun calendarEventTitleNamesSeriesSeasonAndEpisode() {
        val show = show("tt1", "Alpha")
        assertEquals(
            "Alpha • S01E02",
            upcomingEpisodeCalendarEventTitle(episode(show, 1, 2, "2027-01-05")),
        )
        assertEquals(
            "Alpha • S12E03 • Finale",
            upcomingEpisodeCalendarEventTitle(
                episode(show, 12, 3, "2027-01-05").copy(episodeTitle = "Finale"),
            ),
        )
    }
}
