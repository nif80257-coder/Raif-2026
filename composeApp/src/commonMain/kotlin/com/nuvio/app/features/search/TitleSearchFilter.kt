package com.nuvio.app.features.search

/** Items whose title matches [query] with the same normalised word matching as the library search. */
internal fun <T> filterItemsByTitleMatch(
    items: List<T>,
    query: String,
    title: (T) -> String,
): List<T> {
    val normalizedQuery = normalizeSearchText(query)
    if (normalizedQuery.isBlank()) return items
    return items.filter { item -> searchWordScore(title(item), normalizedQuery) != null }
}
