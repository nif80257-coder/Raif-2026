package com.nuvio.app.features.p2p

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class PublicTrackersTest {

    @Test
    fun theSharedListIsLongEnoughToCoverTheStreamsThatNameOnlyAFew() {
        assertTrue(PublicTrackers.All.size >= 20, "expected a complete tracker list")
    }

    @Test
    fun everyTrackerIsAnAnnounceUrl() {
        PublicTrackers.All.forEach { tracker ->
            assertTrue(
                tracker.startsWith("udp://") || tracker.startsWith("http://") || tracker.startsWith("https://"),
                "not an announce URL: $tracker",
            )
            assertTrue(tracker.endsWith("/announce"), "not an announce path: $tracker")
        }
    }

    @Test
    fun theListHasNoDuplicates() {
        assertEquals(PublicTrackers.All.size, PublicTrackers.All.distinct().size)
    }

    @Test
    fun streamTrackersAreKeptAlongsideThePublicOnesWithoutRepeats() {
        val streamTrackers = listOf(
            "udp://tracker.opentrackr.org:1337/announce",
            " udp://stream.example.org:1337/announce ",
            "",
        )

        val combined = PublicTrackers.withStreamTrackers(streamTrackers)

        assertEquals(combined.size, combined.distinct().size)
        assertTrue("udp://stream.example.org:1337/announce" in combined)
        assertEquals(PublicTrackers.All.size + 1, combined.size)
    }

    @Test
    fun unsafeAndUnsupportedStreamTrackersAreRejected() {
        val combined = PublicTrackers.withStreamTrackers(
            listOf(
                "udp://127.0.0.1:6969/announce",
                "http://192.168.1.20:8080/announce",
                "udp://localhost:6969/announce",
                "ftp://tracker.example.org/announce",
                "udp://user@tracker.example.org/announce",
                "udp://tracker.example.org:65536/announce",
                "udp://tracker.example.org:6969/announce#fragment",
                "https://tracker.example.org:443/announce",
            ),
        )

        assertFalse("udp://127.0.0.1:6969/announce" in combined)
        assertFalse("http://192.168.1.20:8080/announce" in combined)
        assertFalse("udp://localhost:6969/announce" in combined)
        assertFalse("ftp://tracker.example.org/announce" in combined)
        assertFalse("udp://user@tracker.example.org/announce" in combined)
        assertFalse("udp://tracker.example.org:65536/announce" in combined)
        assertFalse("udp://tracker.example.org:6969/announce#fragment" in combined)
        assertTrue("https://tracker.example.org:443/announce" in combined)
    }
}
