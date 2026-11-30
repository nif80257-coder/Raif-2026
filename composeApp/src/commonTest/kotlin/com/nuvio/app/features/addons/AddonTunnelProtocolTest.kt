package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AddonTunnelProtocolTest {
    @Test
    fun `a head that arrives in one read is found at its blank line`() {
        val text = "CONNECT addons.example.org:443 HTTP/1.1\r\nHost: addons.example.org\r\n\r\n"
        val buffer = text.encodeToByteArray()

        assertEquals(buffer.size, findAddonTunnelHeadEnd(buffer, 0, buffer.size))
    }

    @Test
    fun `a terminator split across two reads is still found`() {
        val text = "CONNECT addons.example.org:443 HTTP/1.1\r\n\r\n"
        val buffer = text.encodeToByteArray()
        val split = buffer.size - 2

        // The first read ends inside the blank line, so a scan of only the new bytes would miss it.
        assertEquals(-1, findAddonTunnelHeadEnd(buffer, 0, split))
        assertEquals(buffer.size, findAddonTunnelHeadEnd(buffer, split, buffer.size))
    }

    @Test
    fun `a head read one byte at a time is found once its last byte arrives`() {
        val text = "CONNECT addons.example.org:443 HTTP/1.1\r\n\r\n"
        val buffer = text.encodeToByteArray()
        var total = 0
        var end = -1
        while (total < buffer.size && end < 0) {
            val previous = total
            total += 1
            end = findAddonTunnelHeadEnd(buffer, previous, total)
        }

        assertEquals(buffer.size, end)
    }

    @Test
    fun `a head without a blank line is never finished`() {
        val buffer = "CONNECT addons.example.org:443 HTTP/1.1\r\nHost: x\r\n".encodeToByteArray()

        assertEquals(-1, findAddonTunnelHeadEnd(buffer, 0, buffer.size))
    }

    @Test
    fun `a head shorter than the terminator is not a head`() {
        assertEquals(-1, findAddonTunnelHeadEnd(byteArrayOf(13, 10), 0, 2))
    }

    @Test
    fun `a relay starts with both directions open and unfinished`() {
        val state = AddonTunnelRelayState.opened(nowMs = 1_000)

        assertTrue(state.clientReadsOpen)
        assertTrue(state.upstreamReadsOpen)
        assertFalse(state.isFinished)
    }

    @Test
    fun `one finished direction leaves the other open`() {
        val halfClosed = AddonTunnelRelayState
            .opened(nowMs = 1_000)
            .afterDirectionClosed(AddonTunnelDirection.UpstreamToClient, nowMs = 1_100)

        assertFalse(halfClosed.upstreamReadsOpen)
        assertTrue(halfClosed.clientReadsOpen)
        assertFalse(halfClosed.isFinished)
    }

    @Test
    fun `both directions finished ends the relay`() {
        val closed = AddonTunnelRelayState
            .opened(nowMs = 1_000)
            .afterDirectionClosed(AddonTunnelDirection.UpstreamToClient, nowMs = 1_100)
            .afterDirectionClosed(AddonTunnelDirection.ClientToUpstream, nowMs = 1_200)

        assertTrue(closed.isFinished)
    }

    @Test
    fun `traffic restarts the idle clock`() {
        val state = AddonTunnelRelayState.opened(nowMs = 1_000)
            .afterTraffic(nowMs = 50_000)

        assertFalse(state.isIdle(nowMs = 60_000, idleTimeoutMs = 30_000))
        assertTrue(state.isIdle(nowMs = 80_000, idleTimeoutMs = 30_000))
    }

    @Test
    fun `an idle tunnel is given up only after the whole window`() {
        val state = AddonTunnelRelayState.opened(nowMs = 0)

        assertFalse(state.isIdle(nowMs = 299_999, idleTimeoutMs = 300_000))
        assertTrue(state.isIdle(nowMs = 300_000, idleTimeoutMs = 300_000))
    }
}
