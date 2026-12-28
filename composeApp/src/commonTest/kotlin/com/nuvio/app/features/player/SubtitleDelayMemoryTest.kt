package com.nuvio.app.features.player

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class SubtitleDelayMemoryTest {
    @Test
    fun anEpisodeAdjustmentOverridesTheSeriesDelay() {
        assertEquals(0, resolveSubtitleDelayMs(0, 500))
        assertEquals(300, resolveSubtitleDelayMs(300, 500))
        assertEquals(500, resolveSubtitleDelayMs(null, 500))
        assertEquals(0, resolveSubtitleDelayMs(null, null))
    }

    @Test
    fun storedDelaysStayInsideTheAllowedRange() {
        assertEquals(SUBTITLE_DELAY_MAX_MS, resolveSubtitleDelayMs(SUBTITLE_DELAY_MAX_MS + 1, null))
        assertEquals(SUBTITLE_DELAY_MIN_MS, resolveSubtitleDelayMs(null, SUBTITLE_DELAY_MIN_MS - 1))
    }

    @Test
    fun seriesAndMovieTitlesUseTheirOwnKey() {
        assertEquals("tt-series", subtitleDelayMemoryKey(" tt-series ", "Title"))
        assertEquals("Movie Title", subtitleDelayMemoryKey("", " Movie Title "))
        assertNull(subtitleDelayMemoryKey("   ", "  "))
    }
}
