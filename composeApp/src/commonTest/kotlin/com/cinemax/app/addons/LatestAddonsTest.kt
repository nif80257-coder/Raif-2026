package com.cinemax.app.addons

import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * The same manifest installed twice must stay one row: two rows meant the addon was
 * asked twice for every title, and the sources sheet showed it twice.
 */
class LatestAddonsTest {
    private fun addon(manifestUrl: String, name: String, installedAt: Long) = InstalledAddon(
        manifestUrl = manifestUrl,
        id = name.lowercase(),
        name = name,
        version = "1.0.0",
        installedAtEpochMillis = installedAt
    )

    @Test
    fun aRepeatedInstallKeepsTheLatestEntry() {
        val merged = latestAddons(
            listOf(
                addon("https://example.com/a/manifest.json", "Old", 1),
                addon("https://example.com/b/manifest.json", "Other", 2),
                addon("https://example.com/a/manifest.json", "New", 3)
            )
        )
        assertEquals(2, merged.size)
        assertEquals(listOf("New", "Other"), merged.map { it.name })
    }

    @Test
    fun anEmptyOrSingleListIsAnsweredAsItIs() {
        assertEquals(emptyList(), latestAddons(emptyList()))
        val one = listOf(addon("https://example.com/a/manifest.json", "One", 1))
        assertEquals(one, latestAddons(one))
    }
}
