package com.nuvio.app.features.streams

import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
import com.nuvio.app.features.addons.AddonStorage
import kotlinx.atomicfu.locks.SynchronizedObject
import kotlinx.atomicfu.locks.synchronized
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * Remember the releases that failed to open, so the sheet does not offer them first again.
 *
 * The mpv errors ("unrecognized file format", "Failed to open") are often the link rather than the
 * file: the same release plays on the next link a source mints. So a failed release is kept, not
 * hidden — it moves below the copies that have not failed for [RestDurationMs], and a title whose every
 * copy failed still plays. The choice is stored per profile, keyed by the release identity the list
 * already compares ([releaseIdentityKey]).
 *
 * Recording happens where the player reports the failure
 * (`PlayerScreenRuntime.removeFailedStreamFromCache`), so nothing else has to remember it.
 */
internal object StreamReleaseFailureMemory {
    private const val CacheName = "stream-release-failures"

    /** A day: the link is usually re-minted by then, and a longer rest would hide a working file. */
    internal const val RestDurationMs = 24 * 60 * 60 * 1000L

    private val lock = SynchronizedObject()
    private val flowsByProfile = mutableMapOf<Int, MutableStateFlow<Map<String, Long>>>()

    /**
     * The flow for [profileId], created on first use.
     *
     * The maps below are touched from the load coroutine and from the screen at once — the sheet
     * reads the rested keys while the player records a failure on another thread — and a plain map
     * shared by two threads has no protection on this platform. Only the map lookup and insert are
     * under the lock; the storage read that fills a new flow happens outside it.
     */
    private fun flowFor(profileId: Int): MutableStateFlow<Map<String, Long>> {
        synchronized(lock) { flowsByProfile[profileId] }?.let { return it }
        val loaded = MutableStateFlow(loadPersisted(profileId))
        return synchronized(lock) { flowsByProfile.getOrPut(profileId) { loaded } }
    }

    /**
     * The releases of [profileId] that failed inside the rest window, by the release key the list
     * compares. One storage read serves the whole sheet.
     */
    fun restedReleaseKeys(
        profileId: Int,
        nowMs: Long = EpisodeReleaseDatePlatform.nowEpochMs(),
    ): Set<String> {
        val stored = flowFor(profileId).value
        if (stored.isEmpty()) return emptySet()
        return stored
            .filterValues { failedAtMs -> releaseFailureIsRested(failedAtMs = failedAtMs, nowMs = nowMs) }
            .keys
    }

    /** How many releases of [profileId] are still resting inside the failure window. */
    fun restedReleaseCount(
        profileId: Int,
        nowMs: Long = EpisodeReleaseDatePlatform.nowEpochMs(),
    ): Int = countRestedReleases(flowFor(profileId).value, nowMs)

    /** The stored failures of [profileId], so a settings screen keeps its count current. */
    fun failureRecords(profileId: Int): StateFlow<Map<String, Long>> = flowFor(profileId).asStateFlow()

    fun recordFailure(
        profileId: Int,
        releaseKey: String,
        nowMs: Long = EpisodeReleaseDatePlatform.nowEpochMs(),
    ) {
        val key = releaseKey.trim()
        if (key.isEmpty()) return
        val flow = flowFor(profileId)
        val next = flow.value - flow.value.keys
            .filter { storedKey -> !releaseFailureIsRested(flow.value.getValue(storedKey), nowMs) }
            .toSet() + (key to nowMs)
        flow.value = next
        AddonStorage.saveStartupCache(profileId, CacheName, encode(next))
    }

    /** Forgets every failed release, used when the profile's own data is cleared or the viewer asks. */
    fun clear(profileId: Int) {
        val existing = synchronized(lock) { flowsByProfile.remove(profileId) }
        existing?.value = emptyMap()
        AddonStorage.saveStartupCache(profileId, CacheName, "{}")
    }

    private fun loadPersisted(profileId: Int): Map<String, Long> =
        AddonStorage.loadStartupCache(profileId, CacheName)
            ?.let(::decode)
            ?: emptyMap()

    private fun decode(payload: String): Map<String, Long> =
        runCatching {
            (Json.parseToJsonElement(payload) as JsonObject)
                .mapNotNull { (key, value) ->
                    val failedAtMs = (value as? JsonPrimitive)?.content?.toLongOrNull()
                    if (key.isBlank() || failedAtMs == null) null else key to failedAtMs
                }.toMap()
        }.getOrDefault(emptyMap())

    private fun encode(stored: Map<String, Long>): String =
        buildJsonObject {
            stored.forEach { (key, failedAtMs) -> put(key, failedAtMs) }
        }.toString()
}

/**
 * Whether a release that failed at [failedAtMs] is still inside its rest.
 *
 * A failure stamped ahead of [nowMs] counts as rested: it is the clock that moved, not the release
 * that recovered, and offering it first again would repeat the failure the user just saw.
 */
internal fun releaseFailureIsRested(
    failedAtMs: Long,
    nowMs: Long,
    restDurationMs: Long = StreamReleaseFailureMemory.RestDurationMs,
): Boolean = nowMs - failedAtMs < restDurationMs

/** Releases in [stored] whose failure is still inside the rest window at [nowMs]. */
internal fun countRestedReleases(
    stored: Map<String, Long>,
    nowMs: Long,
    restDurationMs: Long = StreamReleaseFailureMemory.RestDurationMs,
): Int = stored.values.count { failedAtMs ->
    releaseFailureIsRested(
        failedAtMs = failedAtMs,
        nowMs = nowMs,
        restDurationMs = restDurationMs,
    )
}

/**
 * The rows of each group with the releases that already failed moved to the end.
 *
 * The order inside each part is kept, so the quality order the list already decided stands; only a
 * failed release's place changes. Nothing is dropped: a release whose every copy failed is still in
 * the list, below the copies that have not.
 */
internal fun List<AddonStreamGroup>.withFailedReleasesLast(
    restedReleaseKeys: Set<String>,
): List<AddonStreamGroup> {
    if (restedReleaseKeys.isEmpty()) return this
    return map { group ->
        val (playing, failed) = group.streams.partition { stream ->
            stream.releaseIdentityKey()?.let(restedReleaseKeys::contains) != true
        }
        if (failed.isEmpty()) group else group.copy(streams = playing + failed)
    }
}
