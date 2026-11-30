package com.nuvio.app.features.addons

import kotlin.time.TimeSource

/** The largest `CONNECT` head the tunnel reads before it gives up on the client. */
internal const val AddonTunnelHeadLimitBytes = 8 * 1024

/**
 * The header a refusal carries on a plain `http` request, and the lowercase form the transport reads.
 *
 * A `CONNECT` refusal reaches the session as a proxy error with no status at all, which is why it is
 * remembered in [AddonTunnelRefusals]. A plain refusal does come back as a response, and a status
 * alone cannot say who refused: a server answers `403` for its own reasons. This header says it was
 * the tunnel, so a real answer is never mistaken for a refused destination.
 */
internal const val AddonTunnelRefusalHeader = "X-Raif-Tunnel-Refused"
internal const val AddonTunnelRefusalHeaderLower = "x-raif-tunnel-refused"

/**
 * The worst case for a tunnel read that has already been reported as ready: a socket that turns out
 * to have nothing after all must not park the thread that relays it.
 */
private const val TERMINATOR_LENGTH = 4

/** One clock for everything that times a tunnel, so an idle relay and a refused host agree. */
private val tunnelClockStart = TimeSource.Monotonic.markNow()

/** Milliseconds since the process started; monotonic, so it cannot jump with the wall clock. */
internal fun addonTunnelNowMs(): Long = tunnelClockStart.elapsedNow().inWholeMilliseconds

/**
 * Finds the end of the request head in [buffer], returning the index just past the blank line that
 * ends it, or -1 while it is still incomplete.
 *
 * Only the bytes [previousTotal]..[total] are new, so the scan starts three bytes before them: a
 * terminator split across two reads is still found, and a head that arrives one byte at a time costs
 * one pass over the buffer rather than one pass per byte.
 */
internal fun findAddonTunnelHeadEnd(buffer: ByteArray, previousTotal: Int, total: Int): Int {
    if (total < TERMINATOR_LENGTH) return -1
    val from = (previousTotal - (TERMINATOR_LENGTH - 1)).coerceAtLeast(0)
    var index = from
    while (index + TERMINATOR_LENGTH <= total) {
        if (
            buffer[index] == '\r'.code.toByte() &&
            buffer[index + 1] == '\n'.code.toByte() &&
            buffer[index + 2] == '\r'.code.toByte() &&
            buffer[index + 3] == '\n'.code.toByte()
        ) {
            return index + TERMINATOR_LENGTH
        }
        index += 1
    }
    return -1
}

/** Which way a byte is travelling through a tunnel. */
internal enum class AddonTunnelDirection {
    /** A read from the client, written to the server: the request side. */
    ClientToUpstream,

    /** A read from the server, written to the client: the response side. */
    UpstreamToClient,
}

/**
 * What a tunnel still has to move, and when it last moved anything.
 *
 * A `CONNECT` tunnel ends one direction before the other whenever either side finishes sending: a
 * server answering and closing its write side is the normal end of every HTTPS exchange, and the
 * client must still be able to read the whole answer. So half of the tunnel is kept open instead of
 * tearing both halves down, and the pair is finished only when both directions are done.
 *
 * The decisions are kept here, away from the sockets, so they can be tested without one.
 */
internal data class AddonTunnelRelayState(
    val clientReadsOpen: Boolean,
    val upstreamReadsOpen: Boolean,
    val lastTrafficMs: Long,
) {
    /** Nothing more can travel in either direction. */
    val isFinished: Boolean
        get() = !clientReadsOpen && !upstreamReadsOpen

    /** Records that bytes moved, so the idle clock restarts. */
    fun afterTraffic(nowMs: Long): AddonTunnelRelayState = copy(lastTrafficMs = nowMs)

    /**
     * Records the end of [direction]: that side stops being read, and whoever relays it shuts the
     * peer's write side so the other side sees the end of the stream rather than waiting for it.
     */
    fun afterDirectionClosed(
        direction: AddonTunnelDirection,
        nowMs: Long,
    ): AddonTunnelRelayState = when (direction) {
        AddonTunnelDirection.ClientToUpstream -> copy(clientReadsOpen = false, lastTrafficMs = nowMs)
        AddonTunnelDirection.UpstreamToClient -> copy(upstreamReadsOpen = false, lastTrafficMs = nowMs)
    }

    /** True once nothing has travelled for [idleTimeoutMs]; a kept-alive TLS connection is not idle. */
    fun isIdle(nowMs: Long, idleTimeoutMs: Long): Boolean = nowMs - lastTrafficMs >= idleTimeoutMs

    companion object {
        fun opened(nowMs: Long): AddonTunnelRelayState =
            AddonTunnelRelayState(
                clientReadsOpen = true,
                upstreamReadsOpen = true,
                lastTrafficMs = nowMs,
            )
    }
}
