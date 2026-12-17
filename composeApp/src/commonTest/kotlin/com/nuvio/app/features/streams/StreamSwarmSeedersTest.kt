package com.nuvio.app.features.streams

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * A swarm's peer count reaches the app only as text, so these fix what each add-on's own wording means
 * and how the list is ordered by it.
 */
class StreamSwarmSeedersTest {

    private fun torrent(
        name: String? = null,
        description: String? = null,
        fileIdx: Int? = 0,
    ) = StreamItem(
        name = name,
        description = description,
        infoHash = "0123456789abcdef0123456789abcdef01234567",
        fileIdx = fileIdx,
        addonName = "Source",
        addonId = "addon:source",
    )

    private fun direct(url: String) = StreamItem(
        name = "1080p · Direct",
        url = url,
        addonName = "Source",
        addonId = "addon:source",
    )

    @Test
    fun torrentioPeerBadgeIsRead() {
        val stream = torrent(name = "Torrentio\n4K\n👤 42 💾 12.5 GB")

        assertEquals(42, stream.torrentSeeders())
    }

    @Test
    fun namedSeedersInDescriptionIsRead() {
        val stream = torrent(description = "Seeders: 128 · Leechers: 3")

        assertEquals(128, stream.torrentSeeders())
    }

    @Test
    fun compactSeederTagIsRead() {
        val stream = torrent(name = "1080p S:12 L:3")

        assertEquals(12, stream.torrentSeeders())
    }

    @Test
    fun streamWithoutANamedCountHasNone() {
        assertNull(torrent(name = "Torrentio\n4K\n💾 12.5 GB").torrentSeeders())
    }

    @Test
    fun directLinkIsNeverASwarm() {
        assertNull(direct("https://example.test/movie.mp4").torrentSeeders())
        assertFalse(direct("https://example.test/movie.mp4").isDeadSwarm())
    }

    @Test
    fun aLabelledEmptySwarmIsDead() {
        assertTrue(torrent(name = "4K 👤 0").isDeadSwarm())
        assertFalse(torrent(name = "4K 👤 1").isDeadSwarm())
        assertFalse(torrent(name = "4K").isDeadSwarm())
    }

    @Test
    fun deadSwarmIsDroppedWhileAnotherCanPlay() {
        val alive = torrent(name = "1080p S:20", fileIdx = 0)
        val dead = torrent(name = "1080p S:0", fileIdx = 1)

        val ordered = listOf(dead, alive).sortedForGroupedDisplay()

        assertEquals(listOf(alive), ordered)
    }

    @Test
    fun aListOfOnlyDeadSwarmsStillShows() {
        val dead = torrent(name = "1080p S:0")

        assertEquals(listOf(dead), listOf(dead).sortedForGroupedDisplay())
    }

    @Test
    fun betterSeededSwarmIsListedFirst() {
        val thin = torrent(name = "1080p S:2", fileIdx = 0)
        val fat = torrent(name = "1080p S:900", fileIdx = 1)

        val ordered = listOf(thin, fat).sortedForGroupedDisplay()

        assertEquals(listOf(fat, thin), ordered)
    }

    @Test
    fun unnamedSwarmSitsBelowANamedOne() {
        val unnamed = torrent(name = "1080p", fileIdx = 0)
        val named = torrent(name = "1080p S:3", fileIdx = 1)

        val ordered = listOf(unnamed, named).sortedForGroupedDisplay()

        assertEquals(listOf(named, unnamed), ordered)
    }
}
