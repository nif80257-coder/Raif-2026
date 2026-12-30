package com.nuvio.app.features.player

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class PlayerProviderFilterMemoryTest {

    @Test
    fun seriesEpisodesShareTheSeriesTitleKey() {
        assertEquals(
            providerFilterTitleKey("series", "tt100", "tt100:1:2"),
            providerFilterTitleKey("series", "tt100", "tt100:1:3"),
        )
    }

    @Test
    fun titleStaysSeparateBetweenTypesAndFallsBackToTheVideoId() {
        assertEquals("movie:tt100", providerFilterTitleKey("movie", "tt100", "tt100"))
        assertEquals("series:tt100", providerFilterTitleKey("series", "tt100", "tt100:1:2"))
        assertEquals("movie:tt100", providerFilterTitleKey("movie", null, "tt100"))
        assertNull(providerFilterTitleKey("movie", null, " "))
    }

    @Test
    fun choosingAllStoresAnEmptyChoiceThatRestoresNoFilter() {
        assertNull(storedProviderFilter(null))
        assertNull(storedProviderFilter(""))
        assertNull(storedProviderFilter("   "))
        assertEquals("addonA", storedProviderFilter(" addonA "))
    }

    @Test
    fun onlyAnAvailableProviderIsRestored() {
        assertEquals("addonA", restoredProviderFilter("addonA", listOf("addonA", "addonB")))
        assertNull(restoredProviderFilter("addonC", listOf("addonA", "addonB")))
        assertNull(restoredProviderFilter(null, listOf("addonA")))
        assertNull(restoredProviderFilter("  ", listOf("addonA")))
        assertNull(restoredProviderFilter("addonA", emptyList()))
    }
}
