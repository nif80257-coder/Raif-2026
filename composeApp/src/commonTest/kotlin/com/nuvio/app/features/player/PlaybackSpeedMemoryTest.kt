package com.nuvio.app.features.player

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PlaybackSpeedMemoryTest {
    @Test
    fun seriesAndMovieTitlesUseTheirOwnKey() {
        assertEquals("tt-series", playbackSpeedMemoryKey(" tt-series ", "Title"))
        assertEquals("Movie Title", playbackSpeedMemoryKey("", " Movie Title "))
        assertNull(playbackSpeedMemoryKey("   ", "  "))
    }

    @Test
    fun choosingNormalSpeedForgetsTheTitle() {
        assertEquals(1.5f, playbackSpeedToRemember(1.5f))
        assertNull(playbackSpeedToRemember(1f))
        assertNull(playbackSpeedToRemember(1.004f))
        assertTrue(isDefaultPlaybackSpeed(1f))
        assertFalse(isDefaultPlaybackSpeed(1.25f))
    }

    @Test
    fun rememberedSpeedFallsBackToTheDefault() {
        assertEquals(1.25f, rememberedPlaybackSpeed(1.25f))
        assertEquals(1f, rememberedPlaybackSpeed(null))
        assertEquals(1f, rememberedPlaybackSpeed(0f))
        assertEquals(4f, rememberedPlaybackSpeed(9f))
        assertEquals(0.25f, rememberedPlaybackSpeed(0.1f))
    }

    @Test
    fun menuOffersNormalSpeedAlongsideTheOtherChoices() {
        assertTrue(1f in PLAYBACK_SPEED_MENU_OPTIONS)
        assertTrue(PLAYBACK_SPEED_MENU_OPTIONS.any { it > 1f })
        assertTrue(PLAYBACK_SPEED_MENU_OPTIONS.any { it < 1f })
        assertEquals(PLAYBACK_SPEED_MENU_OPTIONS.size, PLAYBACK_SPEED_MENU_OPTIONS.distinct().size)
    }
}
