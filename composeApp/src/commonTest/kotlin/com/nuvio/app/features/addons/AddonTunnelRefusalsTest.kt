package com.nuvio.app.features.addons

import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AddonTunnelRefusalsTest {
    @AfterTest
    fun clearRefusals() {
        AddonTunnelRefusals.clear()
    }

    @Test
    fun `a recorded refusal is reported once`() {
        AddonTunnelRefusals.record("addons.example.org", 443, nowMs = 1_000)

        assertTrue(AddonTunnelRefusals.consume("addons.example.org", 443, nowMs = 1_100))
        assertFalse(AddonTunnelRefusals.consume("addons.example.org", 443, nowMs = 1_200))
    }

    @Test
    fun `a refusal is remembered for its window only`() {
        AddonTunnelRefusals.record("addons.example.org", 443, nowMs = 1_000)

        assertFalse(AddonTunnelRefusals.consume("addons.example.org", 443, nowMs = 31_000))
    }

    @Test
    fun `a refusal belongs to its host and port`() {
        AddonTunnelRefusals.record("addons.example.org", 443, nowMs = 1_000)

        assertFalse(AddonTunnelRefusals.consume("other.example.org", 443, nowMs = 1_100))
        assertFalse(AddonTunnelRefusals.consume("addons.example.org", 8443, nowMs = 1_100))
    }

    @Test
    fun `a refusal ignores the case the host was written in`() {
        AddonTunnelRefusals.record("Addons.Example.Org", 443, nowMs = 1_000)

        assertTrue(AddonTunnelRefusals.consume("addons.example.org", 443, nowMs = 1_100))
    }

    @Test
    fun `recording again keeps the newer refusal`() {
        AddonTunnelRefusals.record("addons.example.org", 443, nowMs = 1_000)
        AddonTunnelRefusals.record("addons.example.org", 443, nowMs = 25_000)

        assertTrue(AddonTunnelRefusals.consume("addons.example.org", 443, nowMs = 30_000))
    }

    @Test
    fun `an unrelated host is never reported`() {
        assertFalse(AddonTunnelRefusals.consume("addons.example.org", 443, nowMs = 1_000))
    }
}
