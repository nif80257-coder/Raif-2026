package com.nuvio.app.features.addons

import io.ktor.utils.io.ByteReadChannel
import io.ktor.utils.io.readAvailable

internal expect object AddonStorage {
    fun loadInstalledAddonUrls(profileId: Int): List<String>
    fun saveInstalledAddonUrls(profileId: Int, urls: List<String>)
    fun loadAddonEnabledStates(profileId: Int): Map<String, Boolean>
    fun saveAddonEnabledStates(profileId: Int, states: Map<String, Boolean>)
    fun loadPendingSyncPayload(accountId: String, profileId: Int): String?
    fun savePendingSyncPayload(accountId: String, profileId: Int, payload: String)
    fun clearPendingSyncPayload(accountId: String, profileId: Int)

    /** True once the bundled default add-ons were installed for this profile. */
    fun areDefaultAddonsSeeded(profileId: Int): Boolean
    fun markDefaultAddonsSeeded(profileId: Int)

    /**
     * An opaque blob kept between launches so a cold start does not begin with nothing
     * on screen, scoped to the profile. The callers own the payload format.
     */
    fun loadStartupCache(profileId: Int, name: String): String?
    fun saveStartupCache(profileId: Int, name: String, payload: String)
}

/**
 * How many name lookups the add-on URL layer runs before a request.
 *
 * A transport that pins the address on the connection itself needs none: the check that matters is
 * taken inside the tunnel, at the moment the socket opens, and repeating it here only adds lookups
 * to a path that already has one. A transport that cannot pin answers
 * [AddonAddressLookupsPerRequest] instead, which is the older, weaker check.
 */
internal expect fun addonDestinationAddressLookups(): Int

/** True when the pinned transport carries add-on requests; false while it is being diagnosed. */
internal expect val addonPinnedTransportEnabled: Boolean

/**
 * Ceiling for a manifest, catalog or source list.
 *
 * A Stremio answer is JSON in the hundreds of kilobytes; anything past this comes from a wrong or
 * hostile host, and reading it whole is what turns one bad add-on into a memory spike on a phone.
 * One ceiling for every add-on read, so the transport and the redirect walk cannot drift apart.
 */
internal const val AddonResponseMaxBytes = 8 * 1024 * 1024

/** What a response buffer starts at and grows by, so a small answer costs a small buffer. */
private const val AddonResponseReadChunkBytes = 64 * 1024

internal data class LimitedAddonResponseBody(
    val bytes: ByteArray,
    val truncated: Boolean,
)

/**
 * Reads at most [maxBytes] plus one probe byte, never buffering an unbounded response.
 *
 * The buffer grows with the bytes that actually arrive instead of being reserved at the ceiling:
 * twelve sources answered at once used to reserve twelve times eight megabytes before the first byte
 * of any of them had been read, which is a memory warning waiting to happen on a phone.
 */
internal suspend fun readLimitedAddonResponseBody(
    channel: ByteReadChannel,
    maxBytes: Int = AddonResponseMaxBytes,
): LimitedAddonResponseBody {
    val limit = maxBytes.coerceAtLeast(0)
    if (limit == 0) return LimitedAddonResponseBody(ByteArray(0), truncated = hasMoreBytes(channel))

    var buffer = ByteArray(minOf(limit, AddonResponseReadChunkBytes))
    var total = 0
    while (true) {
        if (total == buffer.size) {
            if (total >= limit) break
            buffer = buffer.copyOf(minOf(limit, buffer.size * 2))
        }
        val count = channel.readAvailable(buffer, total, buffer.size - total)
        if (count == -1) return LimitedAddonResponseBody(buffer.copyOf(total), truncated = false)
        if (count == 0) continue
        total += count
    }

    return LimitedAddonResponseBody(buffer.copyOf(total), truncated = hasMoreBytes(channel))
}

/** True when the channel still holds a byte past the ceiling the caller allowed. */
private suspend fun hasMoreBytes(channel: ByteReadChannel): Boolean {
    val probe = ByteArray(1)
    var count: Int
    do {
        count = channel.readAvailable(probe, 0, probe.size)
    } while (count == 0)
    return count > 0
}

data class RawHttpResponse(
    val status: Int,
    val statusText: String,
    val url: String,
    val body: String,
    val headers: Map<String, String>,
    /** The response body before charset decoding. */
    val bodyBytes: ByteArray = body.encodeToByteArray(),
    val bodyTruncated: Boolean = false,
)

/** Default safety limit for generic and plugin-provided HTTP responses. */
internal const val DefaultRawHttpResponseMaxBytes = 1024 * 1024

/**
 * A plain text GET.
 *
 * [proxied] says who chose the host. It is off for a host this app picked or knows — TMDB, Trakt,
 * Simkl, MDBList, its own update bucket — and on for one a user supplied, because a host chosen in
 * the app is only verified where the tunnel verifies it: a badge rules file is imported from any
 * address the user types, so its address is pinned the same way an add-on's is.
 */
expect suspend fun httpGetText(url: String, proxied: Boolean = false): String

expect suspend fun httpPostJson(url: String, body: String): String

expect suspend fun httpGetTextWithHeaders(
    url: String,
    headers: Map<String, String>,
): String

expect suspend fun httpPostJsonWithHeaders(
    url: String,
    body: String,
    headers: Map<String, String>,
): String

expect suspend fun httpRequestRaw(
    method: String,
    url: String,
    headers: Map<String, String>,
    body: String,
    followRedirects: Boolean = true,
    maxResponseBodyBytes: Int = DefaultRawHttpResponseMaxBytes,
    /** When present, sends these bytes verbatim instead of UTF-8 encoding [body]. */
    bodyBytes: ByteArray? = null,
    /**
     * True for a request to a host this app does not own: an add-on, a provider plugin, or a
     * subtitle file one of them pointed at. Those are the destinations a name can be rebound under,
     * so they are carried by the pinned tunnel. The app's own services (TMDB, Trakt, Simkl, debrid,
     * updates) and a media server on the local network leave this false and keep the plain
     * transport, because their addresses are either known or deliberately private.
     */
    proxied: Boolean = false,
): RawHttpResponse
