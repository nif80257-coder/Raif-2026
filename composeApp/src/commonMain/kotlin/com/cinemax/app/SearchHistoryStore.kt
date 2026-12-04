package com.cinemax.app

import com.russhwolf.settings.Settings

/** The last few queries, offered under the search field like Nuvio does. */
class SearchHistoryStore(
    private val settings: Settings = Settings()
) {
    fun load(): List<String> = runCatching {
        settings.getString(key, "")
            .split('\u001f')
            .map { it.trim() }
            .filter { it.isNotEmpty() }
    }.getOrDefault(emptyList())

    fun add(query: String) {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return
        val next = (listOf(trimmed) + load().filterNot { it.equals(trimmed, ignoreCase = true) })
            .take(MAX_ITEMS)
        settings.putString(key, next.joinToString("\u001f"))
    }

    fun clear() = settings.remove(key)

    /** One viewer's queries are not another's. */
    private val key: String get() = KEY + CinemaxProfiles.suffix

    private companion object {
        const val KEY = "cinemax.search.history.v1"
        const val MAX_ITEMS = 8
    }
}
