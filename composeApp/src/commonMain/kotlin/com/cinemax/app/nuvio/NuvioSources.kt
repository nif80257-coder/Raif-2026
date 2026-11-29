package com.cinemax.app.nuvio

import com.cinemax.app.addons.StreamOption
import com.cinemax.app.addons.StremioBehaviorHints
import com.cinemax.app.addons.StremioProxyHeaders
import com.cinemax.app.addons.StremioStream
import com.cinemax.app.plugins.PluginSecurityPolicy
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withTimeout

/** What running every enabled provider produced, and which ones failed. */
data class NuvioSourceReport(
    val streams: List<StreamOption> = emptyList(),
    /** "<provider>: <reason>" for each provider that threw or timed out. */
    val failures: List<String> = emptyList()
)

/**
 * Runs every enabled Nuvio provider that supports the media type and converts its
 * streams into the same shape Stremio addons produce, labelled with the provider.
 * A provider that fails or times out never hides the others, and its reason is
 * reported so the interface can say why sources are missing.
 */
suspend fun nuvioSourcesFrom(
    client: NuvioProviderClient,
    runtime: NuvioScriptRuntime,
    providers: List<NuvioProviderEntry>,
    request: NuvioMediaRequest
): NuvioSourceReport = coroutineScope {
    val reports = providers
        .filter { it.supportsType(request.mediaType) }
        .map { provider ->
            async {
                try {
                    // The script itself is a network fetch, so the budget covers both
                    // fetching it and running it: one slow provider cannot stall the
                    // rest of the list any longer than this.
                    val streams = withTimeout(PluginSecurityPolicy.NETWORK_TIMEOUT_MILLIS) {
                        val source = client.loadScript(provider.repository, provider.descriptor.filename)
                        runtime.streams(source, request)
                    }
                    val options = streams.mapNotNull { stream -> nuvioStreamOption(provider, stream) }
                    NuvioSourceReport(streams = options)
                } catch (error: CancellationException) {
                    throw error
                } catch (error: Throwable) {
                    val reason = error.message?.takeIf { it.isNotBlank() } ?: "خطأ غير معروف"
                    NuvioSourceReport(failures = listOf("${provider.displayName}: ${reason.take(120)}"))
                }
            }
        }
        .awaitAll()
    NuvioSourceReport(
        streams = reports.flatMap { it.streams },
        failures = reports.flatMap { it.failures }
    )
}

/** The streams only, for callers that do not surface provider failures. */
suspend fun nuvioStreamsFrom(
    client: NuvioProviderClient,
    runtime: NuvioScriptRuntime,
    providers: List<NuvioProviderEntry>,
    request: NuvioMediaRequest
): List<StreamOption> = nuvioSourcesFrom(client, runtime, providers, request).streams

/**
 * One provider stream as the shared source list sees it, or null when the
 * provider returned neither a link nor a torrent hash. A torrent answer is kept
 * with its hash and file index: it is what a peer-to-peer provider did find, and
 * the sheet says it needs a torrent engine instead of the provider looking empty.
 */
fun nuvioStreamOption(provider: NuvioProviderEntry, stream: NuvioStream): StreamOption? {
    val url = stream.url?.trim()?.takeIf { it.isNotBlank() }
    val infoHash = stream.infoHash?.trim()?.takeIf { it.isNotBlank() }
    if (url == null && infoHash == null) return null
    val title = listOfNotNull(stream.title, stream.quality, infoHash?.let { "P2P" })
        .joinToString(" • ")
        .ifBlank { null }
    return StreamOption(
        addonId = provider.providerKey,
        addonName = provider.displayName,
        stream = StremioStream(
            name = stream.name ?: stream.quality ?: provider.descriptor.name,
            title = title,
            url = url,
            infoHash = infoHash,
            fileIdx = if (infoHash == null) null else stream.fileIdx,
            behaviorHints = StremioBehaviorHints(
                proxyHeaders = if (stream.headers.isEmpty()) {
                    null
                } else {
                    StremioProxyHeaders(request = stream.headers)
                },
                videoSizeLabel = stream.size?.takeIf { it.isNotBlank() }
            )
        )
    )
}
