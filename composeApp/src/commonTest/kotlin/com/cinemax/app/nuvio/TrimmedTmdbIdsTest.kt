package com.cinemax.app.nuvio

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * One TMDB id is resolved for every title opened. Keeping each one in its own
 * settings key grew the file without a limit, so the ids now live in one block of
 * lines that is trimmed to its newest entries.
 */
class TrimmedTmdbIdsTest {
    @Test
    fun aShortListIsKeptAsItIs() {
        val ids = mapOf("tt1" to "101", "tt2" to "102")
        assertEquals(ids, trimmedTmdbIds(ids, limit = 400))
    }

    @Test
    fun theOldestAreDroppedFirst() {
        val ids = linkedMapOf<String, String>()
        for (index in 1..10) ids["tt$index"] = index.toString()
        val kept = trimmedTmdbIds(ids, limit = 3)
        assertEquals(3, kept.size)
        assertEquals(listOf("tt8", "tt9", "tt10"), kept.keys.toList())
        assertEquals("10", kept["tt10"])
    }

    @Test
    fun anEmptyLimitKeepsNothing() {
        assertTrue(trimmedTmdbIds(mapOf("tt1" to "1"), limit = 0).isEmpty())
    }

    @Test
    fun whatIsWrittenIsReadBack() {
        val ids = linkedMapOf("tt0111161" to "278", "tt1375666" to "27205")
        assertEquals(ids, decodeTmdbIds(encodeTmdbIds(ids)))
    }

    @Test
    fun aMalformedLineIsSkippedNotGuessed() {
        val read = decodeTmdbIds("tt1=1\n\ntt2\n=9\ntt3=3")
        assertEquals(mapOf("tt1" to "1", "tt3" to "3"), read)
    }
}
