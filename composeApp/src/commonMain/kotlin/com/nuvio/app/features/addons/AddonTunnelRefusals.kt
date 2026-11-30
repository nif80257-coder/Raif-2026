package com.nuvio.app.features.addons

import kotlinx.atomicfu.locks.SynchronizedObject
import kotlinx.atomicfu.locks.synchronized

/**
 * The destinations the pinned tunnel refused, kept for a short while after the refusal.
 *
 * A tunnel answers a refused `CONNECT` with `403` and nothing else: the response never reaches
 * NSURLSession as an HTTP status, so the request fails as a proxy error that looks like every other
 * network failure. Without this record such a request is retried three times with backoff on a
 * destination that will never be accepted, spending the slots the other sources are waiting for.
 * The refusal is remembered here and the transport turns the failure into the destination error the
 * retry policy already treats as final.
 */
internal object AddonTunnelRefusals {
    /** A request that fails later than this is a real network failure, not the refusal. */
    private const val RememberForMs = 30_000L

    private val lock = SynchronizedObject()
    private var refusedAtByAuthority: Map<String, Long> = emptyMap()

    internal fun record(host: String, port: Int, nowMs: Long = addonTunnelNowMs()) {
        synchronized(lock) {
            val authority = authorityKey(host, port)
            refusedAtByAuthority = refusedAtByAuthority
                .filterValues { nowMs - it < RememberForMs }
                .plus(authority to nowMs)
        }
    }

    /** True at most once per refusal, so a retry is not blamed on a record it did not cause. */
    internal fun consume(host: String, port: Int, nowMs: Long = addonTunnelNowMs()): Boolean =
        synchronized(lock) {
            val authority = authorityKey(host, port)
            val refusedAt = refusedAtByAuthority[authority] ?: return@synchronized false
            refusedAtByAuthority = refusedAtByAuthority - authority
            nowMs - refusedAt < RememberForMs
        }

    internal fun clear() {
        synchronized(lock) { refusedAtByAuthority = emptyMap() }
    }

    private fun authorityKey(host: String, port: Int): String = "${host.trim().lowercase()}:$port"
}
