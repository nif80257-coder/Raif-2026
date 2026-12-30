package com.nuvio.app.features.library

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class LibraryWatchedFilterTest {

    @Test
    fun `turning the switch off keeps every section unchanged`() {
        val sections = listOf(section("movie", watchedMovie))

        val result = hideWatchedLibrarySections(
            sections = sections,
            watchedKeys = setOf("movie:tt-watched:-1:-1"),
            fullyWatchedSeriesKeys = emptySet(),
            hideWatched = false,
        )

        assertEquals(sections, result.sections)
        assertEquals(0, result.hiddenCount)
    }

    @Test
    fun `watched movies and fully watched series are removed while the rest stay`() {
        val sections = listOf(
            LibrarySection(
                type = "movie",
                displayTitle = "Movies",
                items = listOf(watchedMovie, unwatchedMovie),
            ),
            LibrarySection(
                type = "series",
                displayTitle = "Series",
                items = listOf(fullyWatchedSeries, partiallyWatchedSeries),
            ),
        )

        val result = hideWatchedLibrarySections(
            sections = sections,
            watchedKeys = setOf(
                "movie:tt-watched:-1:-1",
                "series:tt-partial:1:1",
            ),
            fullyWatchedSeriesKeys = setOf("series:tt-full:-1:-1"),
            hideWatched = true,
        )

        assertEquals(listOf("movie", "series"), result.sections.map { it.type })
        assertEquals(listOf("tt-unwatched"), result.sections[0].items.map { it.id })
        assertEquals(listOf("tt-partial"), result.sections[1].items.map { it.id })
        assertEquals(2, result.hiddenCount)
    }

    @Test
    fun `sections whose titles are all watched are dropped and hidden titles count once`() {
        val sections = listOf(
            LibrarySection(
                type = "watchlist",
                displayTitle = "Watchlist",
                items = listOf(watchedMovie),
            ),
            LibrarySection(
                type = "favorites",
                displayTitle = "Favorites",
                items = listOf(watchedMovie, unwatchedMovie),
            ),
        )

        val result = hideWatchedLibrarySections(
            sections = sections,
            watchedKeys = setOf("movie:tt-watched:-1:-1"),
            fullyWatchedSeriesKeys = emptySet(),
            hideWatched = true,
        )

        assertEquals(listOf("favorites"), result.sections.map { it.type })
        assertEquals(listOf("tt-unwatched"), result.sections.single().items.map { it.id })
        assertEquals(1, result.hiddenCount)
        assertTrue(result.sections.none { it.items.any { item -> item.id == "tt-watched" } })
    }

    private fun section(type: String, vararg items: LibraryItem): LibrarySection =
        LibrarySection(type = type, displayTitle = type, items = items.toList())

    private val watchedMovie = LibraryItem(
        id = "tt-watched",
        type = "movie",
        name = "Watched Movie",
        savedAtEpochMs = 1L,
    )

    private val unwatchedMovie = LibraryItem(
        id = "tt-unwatched",
        type = "movie",
        name = "Unwatched Movie",
        savedAtEpochMs = 2L,
    )

    private val fullyWatchedSeries = LibraryItem(
        id = "tt-full",
        type = "series",
        name = "Finished Show",
        savedAtEpochMs = 3L,
    )

    private val partiallyWatchedSeries = LibraryItem(
        id = "tt-partial",
        type = "series",
        name = "Ongoing Show",
        savedAtEpochMs = 4L,
    )
}
