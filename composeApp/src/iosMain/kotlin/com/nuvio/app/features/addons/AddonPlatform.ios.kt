package com.nuvio.app.features.addons

import io.ktor.client.HttpClient
import io.ktor.client.engine.darwin.Darwin
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.request.accept
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.request
import io.ktor.client.request.setBody
import io.ktor.client.request.url
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsChannel
import io.ktor.http.ContentType
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.Url
import io.ktor.http.isSuccess
import kotlinx.atomicfu.locks.SynchronizedObject
import kotlinx.atomicfu.locks.synchronized
import kotlinx.coroutines.CancellationException
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.network_empty_response_body
import nuvio.composeapp.generated.resources.network_request_failed_http
import org.jetbrains.compose.resources.getString
import platform.Foundation.NSUserDefaults

actual object AddonStorage {
    private const val addonUrlsKey = "installed_manifest_urls"
    private const val addonEnabledStatesKey = "installed_manifest_enabled_states"
    private const val defaultAddonsSeededKey = "default_addons_seeded"

    actual fun loadInstalledAddonUrls(profileId: Int): List<String> =
        NSUserDefaults.standardUserDefaults
            .stringForKey("${addonUrlsKey}_$profileId")
            .orEmpty()
            .lineSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .toList()

    actual fun saveInstalledAddonUrls(profileId: Int, urls: List<String>) {
        NSUserDefaults.standardUserDefaults.setObject(
            urls.joinToString(separator = "\n"),
            forKey = "${addonUrlsKey}_$profileId",
        )
    }

    actual fun loadAddonEnabledStates(profileId: Int): Map<String, Boolean> =
        NSUserDefaults.standardUserDefaults
            .stringForKey("${addonEnabledStatesKey}_$profileId")
            .orEmpty()
            .lineSequence()
            .mapNotNull(::parseEnabledStateLine)
            .toMap()

    actual fun saveAddonEnabledStates(profileId: Int, states: Map<String, Boolean>) {
        val payload = states.entries.joinToString(separator = "\n") { (url, enabled) ->
            "$url\t$enabled"
        }
        NSUserDefaults.standardUserDefaults.setObject(
            payload,
            forKey = "${addonEnabledStatesKey}_$profileId",
        )
    }

    actual fun areDefaultAddonsSeeded(profileId: Int): Boolean =
        NSUserDefaults.standardUserDefaults.boolForKey("${defaultAddonsSeededKey}_$profileId")

    actual fun markDefaultAddonsSeeded(profileId: Int) {
        NSUserDefaults.standardUserDefaults.setBool(
            true,
            forKey = "${defaultAddonsSeededKey}_$profileId",
        )
    }

    actual fun loadPendingSyncPayload(accountId: String, profileId: Int): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(pendingSyncKey(accountId, profileId))

    actual fun savePendingSyncPayload(accountId: String, profileId: Int, payload: String) {
        NSUserDefaults.standardUserDefaults.setObject(payload, forKey = pendingSyncKey(accountId, profileId))
    }

    actual fun clearPendingSyncPayload(accountId: String, profileId: Int) {
        NSUserDefaults.standardUserDefaults.removeObjectForKey(pendingSyncKey(accountId, profileId))
    }

    actual fun loadStartupCache(profileId: Int, name: String): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(startupCacheKey(name, profileId))

    actual fun saveStartupCache(profileId: Int, name: String, payload: String) {
        NSUserDefaults.standardUserDefaults.setObject(
            payload,
            forKey = startupCacheKey(name, profileId),
        )
    }

    private fun pendingSyncKey(accountId: String, profileId: Int): String =
        "pending_user_addons_${profileId}_$accountId"

    private fun startupCacheKey(name: String, profileId: Int): String =
        "startup_cache_${name}_$profileId"
}

private fun parseEnabledStateLine(line: String): Pair<String, Boolean>? {
    val url = line.substringBefore("\t").trim().takeIf { it.isNotEmpty() } ?: return null
    val rawEnabled = line.substringAfter("\t", "true").trim().lowercase()
    val enabled = when (rawEnabled) {
        "false" -> false
        else -> true
    }
    return url to enabled
}

/**
 * Whether add-on traffic is carried by the pinned tunnel.
 *
 * It is on. It was switched off for one build to bisect a launch failure, and that build showed the
 * tunnel is not what a launch touches: the listener opens on the first add-on request, not while the
 * app starts, so a launch that fails does so before this object is ever reached. What is left is a
 * transport that falls back on its own when it cannot listen — a request that arrives before the
 * listener is up keeps the address check in the URL layer — so the two paths differ in cost, never in
 * whether a destination is verified.
 */
private const val PinnedTunnelEnabled = true

actual val addonPinnedTransportEnabled: Boolean
    get() = PinnedTunnelEnabled

/**
 * The tunnel is the check that counts for a destination this app did not choose, so the URL layer
 * does not repeat its name lookups; without the tunnel it falls back to them.
 */
actual fun addonDestinationAddressLookups(): Int =
    if (PinnedTunnelEnabled && AddonPinnedTunnel.portOrNull() != null) {
        0
    } else {
        AddonAddressLookupsPerRequest
    }

/**
 * One client for every request to a host this app chose, and one per pinned tunnel port for the ones
 * it did not.
 *
 * A source sheet asks thirty-three add-ons at once and several of them live on the same host.
 * NSURLSession's default of six connections per host leaves the rest of those answers queued, so the
 * sheet waits for work that could already be in flight; eight keeps a phone's radio busy without
 * opening a door per add-on. `waitsForConnectivity` is off so an offline phone fails at once instead
 * of parking the request until iOS finds a link again.
 *
 * The timeouts are the ones Darwin honours: the request timeout and the socket timeout. A connect
 * timeout is not one of them — this engine ignores it — so an add-on request is bounded where the
 * socket is, inside the tunnel, rather than by a setting that never applied. Sixty seconds was the
 * default request timeout here, and with retries a dead manifest could hold the add-on screen for
 * minutes while the sources behind it never started.
 */
private fun createHttpClient(followRedirects: Boolean, proxyPort: Int? = null): HttpClient =
    HttpClient(Darwin) {
        this.followRedirects = followRedirects
        engine {
            configureSession {
                HTTPMaximumConnectionsPerHost = 8
                waitsForConnectivity = false
                if (proxyPort != null) {
                    // Every request to a host this app does not own is carried by the app's own
                    // tunnel, which refuses a name whose answer is not public and opens the socket to
                    // the address it verified, so the address on the connection is the one checked.
                    // Both schemes are pointed at it: an `https` URL arrives as `CONNECT` and a plain
                    // `http` one in absolute form, and both are verified before a socket exists.
                    // Leaving the HTTP keys out would send a plain request straight out, past every
                    // check — an http add-on host is the one destination nothing else looks at.
                    connectionProxyDictionary = mapOf<Any?, Any?>(
                        "HTTPSEnable" to 1,
                        "HTTPSProxy" to "127.0.0.1",
                        "HTTPSPort" to proxyPort,
                        "HTTPEnable" to 1,
                        "HTTPProxy" to "127.0.0.1",
                        "HTTPPort" to proxyPort,
                    )
                }
            }
        }
        install(HttpTimeout) {
            requestTimeoutMillis = 60_000
            socketTimeoutMillis = 20_000
        }
        expectSuccess = false
    }

/** A pinned client has to name the port it tunnels through, and a reopened tunnel keeps that port. */
private class PinnedClients(
    val following: HttpClient,
    val notFollowing: HttpClient,
)

private val pinnedClientsLock = SynchronizedObject()
private val pinnedClientsByPort = mutableMapOf<Int, PinnedClients>()

private val addonHttpClient = createHttpClient(followRedirects = true)
private val addonNoRedirectHttpClient = createHttpClient(followRedirects = false)

private fun pinnedClients(): PinnedClients? {
    val port = AddonPinnedTunnel.portOrNull() ?: return null
    return synchronized(pinnedClientsLock) {
        pinnedClientsByPort.getOrPut(port) {
            PinnedClients(
                following = createHttpClient(followRedirects = true, proxyPort = port),
                notFollowing = createHttpClient(followRedirects = false, proxyPort = port),
            )
        }
    }
}

private fun addonTunnelRefused(url: String): Boolean {
    val parsed = runCatching { Url(url) }.getOrNull() ?: return false
    return AddonTunnelRefusals.consume(parsed.host, parsed.port)
}

private suspend fun HttpResponse.boundedAddonBodyText(): String {
    val limited = readLimitedAddonResponseBody(bodyAsChannel(), AddonResponseMaxBytes)
    if (limited.truncated) throw IllegalStateException("Add-on response exceeded the size limit")
    return limited.bytes.decodeToString()
}

/**
 * One GET, read with the shared size limit and status rule.
 *
 * [tunnelProxied] adds the tunnel's own word: a `403` it put on a plain `http` request carries the
 * refusal header, and that is a destination this app refuses rather than a server that answered.
 */
private suspend fun readHttpText(
    client: HttpClient,
    url: String,
    tunnelProxied: Boolean,
): String =
    client
        .get(url) {
            accept(ContentType.Application.Json)
        }
        .let { response ->
            val payload = response.boundedAddonBodyText()
            if (tunnelProxied && response.headers[AddonTunnelRefusalHeaderLower] != null) {
                addonTunnelRefused(url)
                throw AddonUnsafeDestinationException()
            }
            if (!response.status.isSuccess()) {
                throw AddonHttpStatusException(
                    statusCode = response.status.value,
                    retryAfterHeader = response.headers[HttpHeaders.RetryAfter],
                    message = getString(Res.string.network_request_failed_http, response.status.value),
                )
            }
            if (payload.isBlank()) {
                throw IllegalStateException(getString(Res.string.network_empty_response_body))
            }
            payload
        }

actual suspend fun httpGetText(url: String, proxied: Boolean): String {
    if (!proxied) return readHttpText(addonHttpClient, url, tunnelProxied = false)
    val pinned = if (PinnedTunnelEnabled) pinnedClients() else null
    if (pinned == null) {
        // The tunnel could not take this request after all, so the check it would have made is made
        // here instead of being skipped. Only the degraded path pays for it twice.
        verifyAddonDestinationIsPublic(url, lookups = AddonAddressLookupsPerRequest)
    }
    return try {
        readHttpText(pinned?.following ?: addonHttpClient, url, tunnelProxied = pinned != null)
    } catch (failure: Throwable) {
        if (failure is CancellationException) throw failure
        // A refused destination arrives as a proxy error, which would otherwise be retried on a host
        // that will never be accepted; it is reported as what it is instead.
        if (pinned != null && addonTunnelRefused(url)) throw AddonUnsafeDestinationException()
        throw failure
    }
}

actual suspend fun httpPostJson(url: String, body: String): String =
    addonHttpClient
        .post(url) {
            accept(ContentType.Application.Json)
            header(HttpHeaders.ContentType, ContentType.Application.Json.toString())
            setBody(body)
        }
        .let { response ->
            val payload = response.boundedAddonBodyText()
            if (!response.status.isSuccess()) {
                error(getString(Res.string.network_request_failed_http, response.status.value))
            }
            if (payload.isBlank()) {
                throw IllegalStateException(getString(Res.string.network_empty_response_body))
            }
            payload
        }

actual suspend fun httpGetTextWithHeaders(
    url: String,
    headers: Map<String, String>,
): String =
    addonHttpClient
        .get(url) {
            accept(ContentType.Application.Json)
            headers.forEach { (key, value) ->
                header(key, value)
            }
        }
        .let { response ->
            val payload = response.boundedAddonBodyText()
            if (!response.status.isSuccess()) {
                throw AddonHttpStatusException(
                    statusCode = response.status.value,
                    retryAfterHeader = response.headers[HttpHeaders.RetryAfter],
                    message = getString(Res.string.network_request_failed_http, response.status.value),
                )
            }
            if (payload.isBlank()) {
                throw IllegalStateException(getString(Res.string.network_empty_response_body))
            }
            payload
        }

actual suspend fun httpPostJsonWithHeaders(
    url: String,
    body: String,
    headers: Map<String, String>,
): String =
    addonHttpClient
        .post(url) {
            accept(ContentType.Application.Json)
            header(HttpHeaders.ContentType, ContentType.Application.Json.toString())
            headers.forEach { (key, value) ->
                header(key, value)
            }
            setBody(body)
        }
        .let { response ->
            val payload = response.boundedAddonBodyText()
            if (!response.status.isSuccess()) {
                error(getString(Res.string.network_request_failed_http, response.status.value))
            }
            if (payload.isBlank()) {
                throw IllegalStateException(getString(Res.string.network_empty_response_body))
            }
            payload
        }

actual suspend fun httpRequestRaw(
    method: String,
    url: String,
    headers: Map<String, String>,
    body: String,
    followRedirects: Boolean,
    maxResponseBodyBytes: Int,
    bodyBytes: ByteArray?,
    proxied: Boolean,
): RawHttpResponse {
    val pinned = if (proxied && PinnedTunnelEnabled) pinnedClients() else null
    if (proxied && pinned == null) {
        // The tunnel could not take this request after all, so the check it would have made is made
        // here instead of being skipped. Only the degraded path pays for it twice.
        verifyAddonDestinationIsPublic(url, lookups = AddonAddressLookupsPerRequest)
    }
    val client = when {
        pinned != null && followRedirects -> pinned.following
        pinned != null -> pinned.notFollowing
        followRedirects -> addonHttpClient
        else -> addonNoRedirectHttpClient
    }

    val response = try {
        client
            .request {
                url(url)
                this.method = HttpMethod.parse(method.uppercase())
                headers.forEach { (key, value) ->
                    header(key, value)
                }
                if (this.method == HttpMethod.Post || this.method == HttpMethod.Put || this.method == HttpMethod.Patch) {
                    setBody(bodyBytes ?: body)
                }
            }
            .let { response ->
                val limited = readLimitedAddonResponseBody(response.bodyAsChannel(), maxResponseBodyBytes)
                val decoded = limited.bytes.decodeToString()
                RawHttpResponse(
                    status = response.status.value,
                    statusText = response.status.description,
                    url = response.call.request.url.toString(),
                    body = if (limited.truncated) "$decoded\n...[truncated]" else decoded,
                    bodyBytes = limited.bytes,
                    bodyTruncated = limited.truncated,
                    headers = response.headers.entries().associate { (name, values) ->
                        name.lowercase() to values.joinToString(",")
                    },
                )
            }
    } catch (failure: Throwable) {
        if (failure is CancellationException) throw failure
        // A refused destination arrives as a proxy error, which would be retried three times on a
        // host that will never be accepted; it is reported as what it is instead.
        if (proxied && addonTunnelRefused(url)) throw AddonUnsafeDestinationException()
        throw failure
    }
    // A plain `http` refusal arrives as a response, not as a failed connection, so it is the header
    // the tunnel put on it that identifies it — its status alone could be the server's own word.
    // The record behind it is consumed, so a later genuine failure on the same host is not blamed
    // on a refusal that has already been reported.
    if (proxied && response.headers[AddonTunnelRefusalHeaderLower] != null) {
        addonTunnelRefused(url)
        throw AddonUnsafeDestinationException()
    }
    return response
}
