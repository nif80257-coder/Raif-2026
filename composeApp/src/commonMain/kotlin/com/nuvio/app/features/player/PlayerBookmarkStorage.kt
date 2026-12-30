package com.nuvio.app.features.player

import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
import kotlinx.atomicfu.locks.SynchronizedObject
import kotlinx.atomicfu.locks.synchronized
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlin.random.Random

internal const val PlayerBookmarkMaxLabelLength = 60

/**
 * A moment marked inside a title. The episode fields are null for a film, and the content id is
 * the title's, so a bookmark of one episode never shows up in another.
 */
@Serializable
data class PlayerBookmark(
    val id: String,
    val contentId: String,
    val positionMs: Long,
    val seasonNumber: Int? = null,
    val episodeNumber: Int? = null,
    val label: String? = null,
    val createdAtMs: Long = 0L,
)

internal expect object PlayerBookmarkStorage {
    fun loadPayload(profileId: Int): String?
    fun savePayload(profileId: Int, payload: String)
}

internal object PlayerBookmarkRepository {
    private const val PayloadKey = "player_bookmarks_payload"
    private const val DuplicateWindowMs = 1_000L
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }
    private val lock = SynchronizedObject()
    private val flowsByProfile = mutableMapOf<Int, MutableStateFlow<List<PlayerBookmark>>>()

    private fun flowFor(profileId: Int): MutableStateFlow<List<PlayerBookmark>> {
        synchronized(lock) { flowsByProfile[profileId] }?.let { return it }
        val loaded = MutableStateFlow(loadPersisted(profileId))
        return synchronized(lock) { flowsByProfile.getOrPut(profileId) { loaded } }
    }

    /** The profile's bookmarks, so a screen listing them updates as they are added or removed. */
    fun bookmarksFlow(profileId: Int): StateFlow<List<PlayerBookmark>> = flowFor(profileId).asStateFlow()

    /** This title's bookmarks for the playing item, earliest first. */
    fun load(
        profileId: Int,
        contentId: String,
        seasonNumber: Int?,
        episodeNumber: Int?,
    ): List<PlayerBookmark> =
        filterPlayerBookmarks(
            bookmarks = flowFor(profileId).value,
            contentId = contentId,
            seasonNumber = seasonNumber,
            episodeNumber = episodeNumber,
        )

    fun add(
        profileId: Int,
        contentId: String,
        positionMs: Long,
        seasonNumber: Int?,
        episodeNumber: Int?,
        label: String? = null,
    ): PlayerBookmark? {
        val content = contentId.trim()
        if (content.isEmpty()) return null
        val position = positionMs.coerceAtLeast(0L)
        val cleanLabel = sanitizePlayerBookmarkLabel(label)
        var result: PlayerBookmark? = null
        update(profileId) { all ->
            val existing = all.firstOrNull { bookmark ->
                bookmark.contentId == content &&
                    bookmark.seasonNumber == seasonNumber &&
                    bookmark.episodeNumber == episodeNumber &&
                    kotlin.math.abs(bookmark.positionMs - position) < DuplicateWindowMs
            }
            if (existing != null) {
                result = existing
                all
            } else {
                val now = EpisodeReleaseDatePlatform.nowEpochMs()
                val bookmark = PlayerBookmark(
                    id = "bookmark-$now-${Random.nextInt(100_000, 999_999)}",
                    contentId = content,
                    positionMs = position,
                    seasonNumber = seasonNumber,
                    episodeNumber = episodeNumber,
                    label = cleanLabel,
                    createdAtMs = now,
                )
                result = bookmark
                all + bookmark
            }
        }
        return result
    }

    fun remove(profileId: Int, bookmarkId: String) {
        update(profileId) { all -> all.filterNot { it.id == bookmarkId } }
    }

    /** Forgets the bookmarks of a title, one episode, or the whole title when no episode is given. */
    fun removeForProgressScope(
        profileId: Int,
        contentId: String,
        seasonNumber: Int? = null,
        episodeNumber: Int? = null,
    ) {
        update(profileId) { all ->
            all.filterNot { bookmark ->
                bookmarkMatchesProgressScope(
                    bookmark = bookmark,
                    contentId = contentId,
                    seasonNumber = seasonNumber,
                    episodeNumber = episodeNumber,
                )
            }
        }
    }

    private fun update(
        profileId: Int,
        transform: (List<PlayerBookmark>) -> List<PlayerBookmark>,
    ): List<PlayerBookmark> {
        val flow = flowFor(profileId)
        return synchronized(lock) {
            val current = flow.value
            val next = transform(current).sortedWith(playerBookmarkOrder)
            if (next != current) {
                flow.value = next
                PlayerBookmarkStorage.savePayload(
                    profileId = profileId,
                    payload = if (next.isEmpty()) "" else json.encodeToString(next),
                )
            }
            next
        }
    }

    private fun loadPersisted(profileId: Int): List<PlayerBookmark> =
        decodePlayerBookmarks(PlayerBookmarkStorage.loadPayload(profileId).orEmpty(), json)
}

private val playerBookmarkOrder: Comparator<PlayerBookmark> =
    compareBy<PlayerBookmark>(
        { it.contentId },
        { it.seasonNumber ?: -1 },
        { it.episodeNumber ?: -1 },
        { it.positionMs },
        { it.createdAtMs },
    )

internal fun sanitizePlayerBookmarkLabel(raw: String?): String? =
    raw?.trim()
        ?.take(PlayerBookmarkMaxLabelLength)
        ?.takeIf { it.isNotEmpty() }

internal fun filterPlayerBookmarks(
    bookmarks: List<PlayerBookmark>,
    contentId: String,
    seasonNumber: Int?,
    episodeNumber: Int?,
): List<PlayerBookmark> {
    val content = contentId.trim()
    if (content.isEmpty()) return emptyList()
    return bookmarks
        .filter { bookmark ->
            bookmark.contentId == content &&
                bookmark.seasonNumber == seasonNumber &&
                bookmark.episodeNumber == episodeNumber
        }
        .sortedWith(compareBy<PlayerBookmark>({ it.positionMs }, { it.createdAtMs }))
}

internal fun bookmarkMatchesProgressScope(
    bookmark: PlayerBookmark,
    contentId: String,
    seasonNumber: Int?,
    episodeNumber: Int?,
): Boolean {
    val content = contentId.trim()
    if (content.isEmpty() || bookmark.contentId != content) return false
    if (seasonNumber == null && episodeNumber == null) return true
    if (seasonNumber != null && bookmark.seasonNumber != seasonNumber) return false
    if (episodeNumber != null && bookmark.episodeNumber != episodeNumber) return false
    return true
}

internal fun decodePlayerBookmarks(
    payload: String,
    json: Json = Json { ignoreUnknownKeys = true },
): List<PlayerBookmark> {
    val trimmed = payload.trim()
    if (trimmed.isEmpty()) return emptyList()
    return runCatching { json.decodeFromString<List<PlayerBookmark>>(trimmed) }
        .getOrDefault(emptyList())
}
