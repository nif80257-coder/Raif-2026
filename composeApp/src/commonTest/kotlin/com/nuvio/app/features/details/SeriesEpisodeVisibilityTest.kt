package com.nuvio.app.features.details

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SeriesEpisodeVisibilityTest {
    private fun episode(number: Int) =
        MetaVideo(id = "show:1:$number", title = "Episode $number", season = 1, episode = number)

    @Test
    fun switchOffKeepsEveryEpisode() {
        val episodes = listOf(episode(1), episode(2), episode(3))
        val display = seasonEpisodesForDisplay(
            episodes = episodes,
            hideWatched = false,
            isWatched = { it.episode == 1 },
        )

        assertEquals(listOf(1, 2, 3), display.episodes.map { it.episode })
        assertFalse(display.showsAllWatchedNote)
    }

    @Test
    fun hidesWatchedEpisodesAndKeepsTheNextUnwatchedFirst() {
        val episodes = listOf(episode(1), episode(2), episode(3), episode(4))
        val display = seasonEpisodesForDisplay(
            episodes = episodes,
            hideWatched = true,
            isWatched = { it.episode == 1 || it.episode == 2 },
        )

        assertEquals(listOf(3, 4), display.episodes.map { it.episode })
        assertEquals(3, display.episodes.first().episode)
        assertFalse(display.showsAllWatchedNote)
    }

    @Test
    fun allWatchedSeasonShowsTheHeaderNote() {
        val episodes = listOf(episode(1), episode(2))
        val display = seasonEpisodesForDisplay(
            episodes = episodes,
            hideWatched = true,
            isWatched = { true },
        )

        assertTrue(display.episodes.isEmpty())
        assertTrue(display.showsAllWatchedNote)
    }

    @Test
    fun anEmptySeasonDoesNotShowTheNote() {
        val display = seasonEpisodesForDisplay(
            episodes = emptyList(),
            hideWatched = true,
            isWatched = { true },
        )

        assertTrue(display.episodes.isEmpty())
        assertFalse(display.showsAllWatchedNote)
    }
}
