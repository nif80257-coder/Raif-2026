package com.nuvio.app.features.addons

import io.ktor.utils.io.ByteReadChannel
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AddonResponseBodyTest {
    @Test
    fun `response reader truncates without buffering past limit`() = runTest {
        val response = readLimitedAddonResponseBody(ByteReadChannel("abcdef"), maxBytes = 3)

        assertContentEquals("abc".encodeToByteArray(), response.bytes)
        assertTrue(response.truncated)
    }

    @Test
    fun `response exactly at limit is not truncated`() = runTest {
        val response = readLimitedAddonResponseBody(ByteReadChannel("abc"), maxBytes = 3)

        assertContentEquals("abc".encodeToByteArray(), response.bytes)
        assertFalse(response.truncated)
    }

    @Test
    fun `zero byte limit still detects a nonempty response`() = runTest {
        val response = readLimitedAddonResponseBody(ByteReadChannel("a"), maxBytes = 0)

        assertContentEquals(byteArrayOf(), response.bytes)
        assertTrue(response.truncated)
    }

    @Test
    fun `a body larger than the first chunk is read whole`() = runTest {
        val payload = ByteArray(200_000) { index -> (index % 251).toByte() }

        val response = readLimitedAddonResponseBody(ByteReadChannel(payload), maxBytes = 8 * 1024 * 1024)

        assertContentEquals(payload, response.bytes)
        assertFalse(response.truncated)
    }

    @Test
    fun `a body that reaches the limit exactly is not truncated`() = runTest {
        val payload = ByteArray(100_000) { index -> (index % 97).toByte() }

        val response = readLimitedAddonResponseBody(ByteReadChannel(payload), maxBytes = 100_000)

        assertContentEquals(payload, response.bytes)
        assertFalse(response.truncated)
    }

    @Test
    fun `a body past the limit keeps only the limit`() = runTest {
        val payload = ByteArray(100_000) { index -> (index % 97).toByte() }

        val response = readLimitedAddonResponseBody(ByteReadChannel(payload), maxBytes = 70_000)

        assertContentEquals(payload.copyOf(70_000), response.bytes)
        assertTrue(response.truncated)
    }
}
