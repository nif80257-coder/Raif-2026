package com.cinemax.app

import com.cinemax.app.addons.StremioMetaPreview
import com.cinemax.app.core.canonicalMediaKey
import com.russhwolf.settings.Settings
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

@Serializable
data class WatchProgress(
    val item: StremioMetaPreview,
    val positionMillis: Long,
    val durationMillis: Long,
    val updatedAtEpochMillis: Long,
    /** Set for series episodes, whose stream ids look like "tt1234:1:2". */
    val videoId: String? = null,
    /** Human-readable episode label kept for the continue-watching row. */
    val videoLabel: String? = null
) {
    /** Continue-watching is tracked per episode, so each entry needs its own key. */
    val key: String
        get() = videoId ?: item.id

    val progressFraction: Float
        get() = if (durationMillis > 0L) (positionMillis.toFloat() / durationMillis).coerceIn(0f, 1f) else 0f
}

/** Local continue-watching history, updated from the native player's real timeline. */
class WatchProgressStore(
    private val settings: Settings = Settings()
) {
    private val json = Json { ignoreUnknownKeys = true }

    fun load(): List<WatchProgress> = runCatching {
        json.decodeFromString(ListSerializer(WatchProgress.serializer()), settings.getString(key, "[]"))
            .filter { it.positionMillis > 0L && it.durationMillis > 0L && it.positionMillis < it.durationMillis }
            .sortedByDescending { it.updatedAtEpochMillis }
            .let { stored ->
                // One movie resume point per title, even under two catalog ids.
                val unique = stored.distinctBy { entry ->
                    canonicalMediaKey(entry.item) + "|" + (entry.videoId ?: "")
                }
                if (unique.size != stored.size) saveAll(unique)
                unique
            }
    }.getOrDefault(emptyList())

    fun save(progress: WatchProgress) {
        if (progress.durationMillis <= 0L || progress.positionMillis < 0L) return
        val current = load().filterNot { it.key == progress.key }
        val next = if (progress.positionMillis >= progress.durationMillis - 15_000L) current
            else listOf(progress) + current
        settings.putString(key, json.encodeToString(ListSerializer(WatchProgress.serializer()), next.take(MAX_ITEMS)))
    }

    fun remove(key: String) {
        settings.putString(
            this.key,
            json.encodeToString(ListSerializer(WatchProgress.serializer()), load().filterNot { it.key == key })
        )
    }

    /** Forgets every resume point, for the "clear playback history" action. */
    fun clear() {
        settings.remove(key)
    }

    /** Rewrites the whole list, used by the one-time de-duplication on load. */
    private fun saveAll(items: List<WatchProgress>) {
        settings.putString(key, json.encodeToString(ListSerializer(WatchProgress.serializer()), items.take(MAX_ITEMS)))
    }

    /** Replaces the history with a restored snapshot. */
    fun restore(items: List<WatchProgress>) {
        saveAll(
            items.filter { it.durationMillis > 0L && it.positionMillis > 0L && it.positionMillis < it.durationMillis }
                .sortedByDescending { it.updatedAtEpochMillis }
        )
    }

    /** Resume points belong to the profile in force, so the key carries its suffix. */
    private val key: String get() = KEY + CinemaxProfiles.suffix

    private companion object {
        const val KEY = "cinemax.watch.progress.v1"
        const val MAX_ITEMS = 30
    }
}
