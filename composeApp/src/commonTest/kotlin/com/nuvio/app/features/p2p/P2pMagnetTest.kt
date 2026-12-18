package com.nuvio.app.features.p2p

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class P2pMagnetTest {
    @Test
    fun v1HashAndTrackersAreCanonicalEncodedAndDeduplicated() {
        val hash = "ABCDEF0123456789ABCDEF0123456789ABCDEF01"
        val tracker = "udp://tracker.example.org:80/announce?key=hello world"
        val magnet = buildP2pMagnetUri(hash, listOf("", tracker, " ", tracker))

        assertTrue(magnet.startsWith("magnet:?xt=urn:btih:${hash.lowercase()}"))
        assertEquals(1, magnet.windowed("&tr=".length).count { it == "&tr=" })
        assertTrue(magnet.endsWith("udp%3A%2F%2Ftracker.example.org%3A80%2Fannounce%3Fkey%3Dhello%20world"))
    }

    @Test
    fun v2HashUsesMultihashTopic() {
        val hash = "a".repeat(64)
        assertTrue(buildP2pMagnetUri(hash, emptyList()).contains("xt=urn:btmh:1220$hash"))
    }

    @Test
    fun base32V1HashIsConvertedToCanonicalHex() {
        val base32 = "b" + "a".repeat(31)
        val expectedHex = "08" + "00".repeat(19)

        assertTrue(buildP2pMagnetUri(base32, emptyList()).contains("xt=urn:btih:$expectedHex"))
    }

    @Test
    fun invalidHashIsRejectedBeforeNativeWork() {
        assertFailsWith<IllegalArgumentException> {
            buildP2pMagnetUri("not-a-hash", emptyList())
        }
    }

    @Test
    fun unsafeTrackersAreNotWrittenIntoTheMagnet() {
        val hash = "a".repeat(40)
        val magnet = buildP2pMagnetUri(
            hash,
            listOf(
                "udp://127.0.0.1:6969/announce",
                "udp://tracker.example.org:6969/announce",
                "ftp://tracker.example.org/announce",
            ),
        )

        assertFalse("127.0.0.1" in magnet)
        assertFalse("ftp%3A" in magnet)
        assertEquals(1, magnet.windowed("&tr=".length).count { it == "&tr=" })
    }
}
