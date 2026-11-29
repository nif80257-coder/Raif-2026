package com.nuvio.app.features.streams

import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
import com.nuvio.app.features.addons.AddonStorage
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * Keeps the last stream list every add-on returned for a title.
 *
 * Opening the source sheet currently starts from an empty list and waits for the
 * slowest add-on. With this the sheet opens on the sources found last time, in the
 * same quality order, while the live responses arrive and replace them group by group.
 *
 * The cache is deliberately small: a handful of titles, a capped payload per add-on and
 * a capped number of add-ons per title. It is a head start, not a source of truth, so
 * anything over budget is simply not kept.
 */
internal object StreamResponseCache {
    /** Titles remembered at once; the oldest is dropped when a new one appears. */
    private const val MaxContentKeys = 6

    /** A single add-on response bigger than this is not stored. */
    internal const val MaxAddonPayloadChars = 6_000

    /**
     * How long a remembered list may open the sheet.
     *
     * The links inside a payload are signed and short-lived, so an old answer is worse than no
     * answer: the sheet fills with rows whose first tap fails. Half a day keeps the head start for
     * a binge without carrying yesterday's dead links into today.
     */
    private const val MaxAgeMs = 12 * 60 * 60 * 1000L

    /** Total add-on payloads kept per title. */
    internal const val MaxAddonsPerContent = 24

    /** Total characters kept per title. */
    internal const val MaxContentChars = 40_000

    private const val cacheName = "stream_responses"

    private val json = Json { ignoreUnknownKeys = true }

    @Serializable
    private data class Entry(
        val cachedAtMs: Long = 0L,
        val payloads: Map<String, String> = emptyMap(),
        /**
         * When each payload arrived. The entry's own timestamp is rewritten every time any add-on
         * answers, so without this an answer kept from ten minutes ago would look as fresh as the
         * one that just arrived.
         */
        val payloadTimesMs: Map<String, Long> = emptyMap(),
    )

    @Serializable
    private data class Snapshot(
        val entries: Map<String, Entry> = emptyMap(),
    )

    /** The cache key for a title, shared with the playback-link cache. */
    fun contentKey(
        type: String,
        videoId: String,
        parentMetaId: String? = null,
        season: Int? = null,
        episode: Int? = null,
    ): String = StreamLinkCacheRepository.contentKey(
        type = type,
        videoId = videoId,
        parentMetaId = parentMetaId,
        season = season,
        episode = episode,
    )

    /**
     * The payloads young enough to answer a new request without the network.
     *
     * Reopening a title, or opening the player's own source panel after the sheet, used to ask
     * every add-on again; when the previous answer is seconds old it can stand in for the request
     * and the list is on screen immediately. A forced refresh never comes through here.
     */
    fun freshPayloads(
        profileId: Int,
        contentKey: String,
        maxAgeMs: Long,
        nowMs: Long = EpisodeReleaseDatePlatform.nowEpochMs(),
    ): Map<String, String> {
        if (contentKey.isBlank() || maxAgeMs <= 0L) return emptyMap()
        val entry = readEntries(profileId)[contentKey] ?: return emptyMap()
        if (entry.payloads.isEmpty()) return emptyMap()
        return entry.payloads.filter { (addonId, payload) ->
            isFreshPayload(entry.payloadTimesMs[addonId], nowMs, maxAgeMs) && payload.isNotBlank()
        }
    }

    fun load(profileId: Int, contentKey: String): Map<String, String> {
        if (contentKey.isBlank()) return emptyMap()
        val entry = readEntries(profileId)[contentKey] ?: return emptyMap()
        val age = EpisodeReleaseDatePlatform.nowEpochMs() - entry.cachedAtMs
        if (entry.cachedAtMs <= 0L || age > MaxAgeMs) return emptyMap()
        return entry.payloads
    }

    /**
     * Keeps one add-on's answer for a title, and says whether it was kept.
     *
     * The answer matters to the caller: the warm-up remembers a title it did not cache as one where
     * every source answered with nothing, which left a title whose payloads are over budget uncached
     * for a day even though its sources had answered.
     */
    fun save(
        profileId: Int,
        contentKey: String,
        addonId: String,
        payload: String,
        nowMs: Long = EpisodeReleaseDatePlatform.nowEpochMs(),
    ): Boolean {
        if (contentKey.isBlank() || addonId.isBlank() || payload.isBlank()) return false

        val entries = readEntries(profileId).toMutableMap()
        val existingEntry = entries[contentKey]
        val existing = existingEntry?.payloads.orEmpty()
        val usedChars = existing.entries.sumOf { (id, value) -> if (id == addonId) 0 else value.length }
        if (
            !payloadFitsTitleBudget(
                addonAlreadyStored = addonId in existing,
                storedAddonCount = existing.size,
                storedCharsWithoutThisAddon = usedChars,
                payloadLength = payload.length,
            )
        ) {
            return false
        }

        entries[contentKey] = Entry(
            cachedAtMs = nowMs,
            payloads = existing + (addonId to payload),
            payloadTimesMs = existingEntry?.payloadTimesMs.orEmpty() + (addonId to nowMs),
        )
        writeEntries(profileId, trimToNewest(entries))
        return true
    }

    /**
     * Whether one add-on's payload fits a title's budget, given what the title already holds.
     *
     * An add-on that is already stored may be replaced whatever the title holds: it takes its own
     * space back, so the budget would otherwise freeze a title at its first saved answers forever.
     */
    internal fun payloadFitsTitleBudget(
        addonAlreadyStored: Boolean,
        storedAddonCount: Int,
        storedCharsWithoutThisAddon: Int,
        payloadLength: Int,
        maxAddonPayloadChars: Int = MaxAddonPayloadChars,
        maxAddonsPerTitle: Int = MaxAddonsPerContent,
        maxCharsPerTitle: Int = MaxContentChars,
    ): Boolean {
        if (payloadLength <= 0 || payloadLength > maxAddonPayloadChars) return false
        if (addonAlreadyStored) return true
        return storedAddonCount < maxAddonsPerTitle &&
            storedCharsWithoutThisAddon + payloadLength <= maxCharsPerTitle
    }

    fun clear(profileId: Int) {
        AddonStorage.saveStartupCache(profileId = profileId, name = cacheName, payload = "")
    }

    /**
     * Records that this title was asked about, even when every source answered with nothing.
     *
     * [save] only keeps what is worth showing again, so a title where all sources were silent
     * left no trace and the warm-up asked all thirty-three of them again on the next launch.
     * This keeps the visit itself, with no payloads, so the answer "nothing here" is remembered
     * too.
     */
    fun markChecked(
        profileId: Int,
        contentKey: String,
        nowMs: Long = EpisodeReleaseDatePlatform.nowEpochMs(),
    ) {
        if (contentKey.isBlank()) return
        val entries = readEntries(profileId).toMutableMap()
        val existing = entries[contentKey]
        if (!existing?.payloads.isNullOrEmpty()) return
        entries[contentKey] = Entry(cachedAtMs = nowMs, payloads = emptyMap())
        writeEntries(profileId, trimToNewest(entries))
    }

    /** Whether this title was asked about within [maxAgeMs], whatever the sources answered. */
    fun wasCheckedWithin(
        profileId: Int,
        contentKey: String,
        maxAgeMs: Long,
    ): Boolean {
        if (contentKey.isBlank() || maxAgeMs <= 0L) return false
        val entry = readEntries(profileId)[contentKey] ?: return false
        if (entry.cachedAtMs <= 0L) return false
        return EpisodeReleaseDatePlatform.nowEpochMs() - entry.cachedAtMs <= maxAgeMs
    }

    private fun trimToNewest(entries: Map<String, Entry>): Map<String, Entry> {
        if (entries.size <= MaxContentKeys) return entries
        return entries.entries
            .sortedByDescending { (_, entry) -> entry.cachedAtMs }
            .take(MaxContentKeys)
            .associate { (key, entry) -> key to entry }
    }

    /** Whether a payload saved at [savedAtMs] may stand in for a request at [nowMs]. */
    internal fun isFreshPayload(savedAtMs: Long?, nowMs: Long, maxAgeMs: Long): Boolean {
        if (savedAtMs == null || savedAtMs <= 0L || maxAgeMs <= 0L) return false
        val age = nowMs - savedAtMs
        return age in 0..maxAgeMs
    }

    private fun readEntries(profileId: Int): Map<String, Entry> {
        val raw = AddonStorage.loadStartupCache(profileId, cacheName)
            ?.takeIf { it.isNotBlank() }
            ?: return emptyMap()
        return runCatching { json.decodeFromString(Snapshot.serializer(), raw) }
            .getOrNull()
            ?.entries
            .orEmpty()
    }

    private fun writeEntries(profileId: Int, entries: Map<String, Entry>) {
        AddonStorage.saveStartupCache(
            profileId = profileId,
            name = cacheName,
            payload = json.encodeToString(Snapshot.serializer(), Snapshot(entries)),
        )
    }
}
