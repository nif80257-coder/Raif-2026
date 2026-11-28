package com.nuvio.app.features.settings

import com.nuvio.app.features.addons.AddonManifest
import com.nuvio.app.features.addons.AddonResource

internal const val AddonHealthCheckTimeoutMs = 10_000L
internal const val AddonHealthCheckSlowThresholdMs = 2_500L
internal const val AddonHealthCheckKnownVideoId = "tt0111601"

internal enum class AddonHealthStatus {
    OK,
    SLOW,
    DOWN,
    DISABLED,
}

internal enum class AddonSupportedType {
    CATALOGS,
    META,
    STREAMS,
    SUBTITLES,
}

internal data class AddonKnownContentTest(
    val videoId: String,
    val streamCount: Int? = null,
    val subtitleCount: Int? = null,
    val streamsTimedOut: Boolean = false,
    val subtitlesTimedOut: Boolean = false,
    val streamsError: String? = null,
    val subtitlesError: String? = null,
)

internal data class AddonCheckResult(
    val manifestUrl: String,
    val addonId: String,
    val name: String,
    val enabled: Boolean,
    val status: AddonHealthStatus,
    val responseTimeMs: Long?,
    val manifestParsed: Boolean,
    val manifestError: String?,
    val manifestVersion: String?,
    val supportedTypes: Set<AddonSupportedType>,
    val catalogsCount: Int,
    val knownTest: AddonKnownContentTest,
    val changedSinceLastCheck: Boolean?,
    val checkedAtEpochMs: Long,
)

internal fun AddonManifest.addonSupportedTypes(): Set<AddonSupportedType> = buildSet {
    if (catalogs.isNotEmpty() || resources.any { it.name.equals("catalog", true) }) {
        add(AddonSupportedType.CATALOGS)
    }
    if (resources.any { it.name.equals("meta", true) }) {
        add(AddonSupportedType.META)
    }
    if (resources.any { it.name.equals("stream", true) || it.name.equals("streams", true) }) {
        add(AddonSupportedType.STREAMS)
    }
    if (resources.any { it.name.equals("subtitles", true) || it.name.equals("subtitle", true) }) {
        add(AddonSupportedType.SUBTITLES)
    }
}

internal fun AddonManifest.supportsAddonType(type: AddonSupportedType): Boolean =
    type in addonSupportedTypes()

/** One known-content request the settings check may send, and the type it is sent for. */
internal data class AddonResourceProbe(
    val resource: String,
    val type: String,
    val videoId: String,
)

/**
 * The known-content probes a source may be asked for.
 *
 * A manifest declares each resource with the `types` and `idPrefixes` it serves, and asking outside
 * that declaration gets a 404 from a source that is working: the probe id is always an IMDb id, so a
 * source that serves `kitsu:` ids, or one that carries series only, answered "no links" to a question
 * it was never asked. The probe list here is what the manifest itself allows.
 */
internal fun AddonManifest.knownContentProbes(
    videoId: String = AddonHealthCheckKnownVideoId,
): List<AddonResourceProbe> =
    KNOWN_CONTENT_PROBE_RESOURCES.mapNotNull { resourceName ->
        val declared = resources.firstOrNull { resource -> resource.matchesProbeResource(resourceName) }
            ?: return@mapNotNull null
        val type = KNOWN_CONTENT_PROBE_TYPES.firstOrNull { probeType ->
            declared.types.isEmpty() || declared.types.any { it.equals(probeType, ignoreCase = true) }
        } ?: return@mapNotNull null
        // The probe id is an IMDb id: a source that declares other prefixes was never able to answer.
        if (declared.idPrefixes.isNotEmpty() && declared.idPrefixes.none { prefix -> videoId.startsWith(prefix) }) {
            return@mapNotNull null
        }
        AddonResourceProbe(resource = resourceName, type = type, videoId = videoId)
    }

private val KNOWN_CONTENT_PROBE_RESOURCES = listOf("stream", "subtitles")
private val KNOWN_CONTENT_PROBE_TYPES = listOf("movie", "series")

private fun AddonResource.matchesProbeResource(resourceName: String): Boolean =
    name.equals(resourceName, ignoreCase = true) ||
        name.equals(resourceName.removeSuffix("s"), ignoreCase = true) ||
        name.equals("${resourceName}s", ignoreCase = true)

/** Stable descriptor used to detect manifest changes between checks. */
internal fun AddonManifest.addonFingerprint(): String = buildString {
    append(id)
    append('|')
    append(version)
    append('|')
    append(types.joinToString(","))
    append('|')
    append(
        resources.joinToString(",") { resource ->
            resource.name + ":" + resource.types.joinToString("+")
        },
    )
    append('|')
    append(catalogs.joinToString(",") { catalog -> catalog.type + "/" + catalog.id + "/" + catalog.name })
}
