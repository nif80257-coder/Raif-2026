package com.nuvio.app.features.search

import com.nuvio.app.features.tmdb.TmdbService
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * The English query a title typed in Arabic stands for.
 *
 * Most catalogues are built around English names: a source that answers "Dune" answers nothing to
 * "الكثيب". TMDB is asked for the query as typed — it indexes Arabic titles — and the English title
 * of the best match is what a catalogue that answered nothing is asked a second time. The answer is
 * cached per typed query, so a search over sixty sources costs one lookup, not sixty, and a query that
 * resolves to nothing is remembered as nothing instead of being asked again on every keystroke.
 */
internal object SearchArabicResolver {
    private const val MaxCachedQueries = 64
    private val cache = mutableMapOf<String, String?>()
    private val mutex = Mutex()

    /** The English title [query] resolves to, or null when it is already English or not found. */
    internal suspend fun englishQueryFor(query: String, mediaType: String? = null): String? {
        if (!containsArabicScript(query)) return null
        val key = normalizeSearchText(query)
        if (key.isBlank()) return null
        mutex.withLock {
            if (cache.containsKey(key)) return cache[key]
        }

        val resolved = TmdbService.searchOriginalTitle(query, mediaType)
            ?.takeIf { title -> normalizeSearchText(title) != key }

        mutex.withLock {
            if (cache.size >= MaxCachedQueries) cache.clear()
            cache[key] = resolved
        }
        return resolved
    }

    /** Forgets the memoized lookups, for when the profile or its TMDB settings change. */
    internal fun clear() {
        cache.clear()
    }
}
