package com.nuvio.app.features.player

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PlayerBookmarkTest {
    @Test
    fun labelIsTrimmedOptionalAndKeptShort() {
        assertNull(sanitizePlayerBookmarkLabel(null))
        assertNull(sanitizePlayerBookmarkLabel("   "))
        assertEquals("Fight scene", sanitizePlayerBookmarkLabel("  Fight scene  "))
        assertEquals(
            PlayerBookmarkMaxLabelLength,
            sanitizePlayerBookmarkLabel("x".repeat(PlayerBookmarkMaxLabelLength + 20))?.length,
        )
    }

    @Test
    fun bookmarksAreFilteredByTitleAndEpisodeAndOrderedByTime() {
        val later = bookmark(id = "later", contentId = "show", positionMs = 20_000L, season = 1, episode = 2)
        val earlier = bookmark(id = "earlier", contentId = "show", positionMs = 5_000L, season = 1, episode = 2)
        val otherEpisode = bookmark(id = "other", contentId = "show", positionMs = 1_000L, season = 1, episode = 3)
        val movie = bookmark(id = "movie", contentId = "film", positionMs = 1_000L)
        val all = listOf(later, otherEpisode, earlier, movie)

        assertEquals(
            listOf(earlier, later),
            filterPlayerBookmarks(all, contentId = "show", seasonNumber = 1, episodeNumber = 2),
        )
        assertEquals(
            listOf(movie),
            filterPlayerBookmarks(all, contentId = "film", seasonNumber = null, episodeNumber = null),
        )
        assertEquals(emptyList(), filterPlayerBookmarks(all, contentId = "", seasonNumber = 1, episodeNumber = 2))
    }

    @Test
    fun progressScopeMatchesWholeTitleOrOneEpisode() {
        val episodeBookmark = bookmark(id = "ep", contentId = "show", positionMs = 1_000L, season = 1, episode = 2)
        val otherEpisodeBookmark = bookmark(id = "other", contentId = "show", positionMs = 2_000L, season = 1, episode = 3)
        val movieBookmark = bookmark(id = "movie", contentId = "film", positionMs = 3_000L)

        assertTrue(bookmarkMatchesProgressScope(episodeBookmark, "show", seasonNumber = null, episodeNumber = null))
        assertTrue(bookmarkMatchesProgressScope(episodeBookmark, "show", seasonNumber = 1, episodeNumber = 2))
        assertFalse(bookmarkMatchesProgressScope(episodeBookmark, "show", seasonNumber = 1, episodeNumber = 3))
        assertTrue(bookmarkMatchesProgressScope(movieBookmark, "film", seasonNumber = null, episodeNumber = null))
        assertFalse(bookmarkMatchesProgressScope(otherEpisodeBookmark, "film", seasonNumber = null, episodeNumber = null))
        assertFalse(bookmarkMatchesProgressScope(episodeBookmark, "", seasonNumber = 1, episodeNumber = 2))
    }

    private fun bookmark(
        id: String,
        contentId: String,
        positionMs: Long,
        season: Int? = null,
        episode: Int? = null,
    ) = PlayerBookmark(
        id = id,
        contentId = contentId,
        positionMs = positionMs,
        seasonNumber = season,
        episodeNumber = episode,
        createdAtMs = positionMs,
    )
}
