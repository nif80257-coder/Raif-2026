package com.nuvio.app.features.catalog

import com.nuvio.app.features.home.MetaPreview

/**
 * One catalog page kept so the shelf can be shown before its fresh request answers.
 *
 * Opening a catalog cleared the list and waited for the network again, so flipping between two
 * shelves showed a spinner on every return even when the answer was seconds old. The kept page is
 * not a source of truth: the live request still runs and replaces it, and a manual refresh never
 * reads it.
 */
internal data class CachedCatalogPage(
    val cacheKey: String,
    val items: List<MetaPreview>,
    val nextSkip: Int?,
    val cachedAtMs: Long,
)

/**
 * How old a kept page may be and still stand in for a request.
 *
 * A catalog page lists titles a source answered from its own index, and an add-on's index can
 * change within minutes (a new episode, a removed title): the head start is short enough that
 * the live answer, not the kept one, is what the viewer browses by.
 */
internal const val CATALOG_PAGE_MAX_AGE_MS = 5 * 60 * 1000L

/** How many catalogs are kept at once; the least recently answered page is dropped first. */
internal const val CATALOG_PAGE_CACHE_LIMIT = 8

/**
 * The kept page for [cacheKey] when it is young enough to show for a request at [nowMs], or null.
 *
 * A page with no items is not kept as an answer to show: an empty list as the head start is worse
 * than the loading state. A clock that moved backwards is read as stale, because a kept page
 * cannot prove how old it is against a clock that no longer agrees with it.
 */
internal fun List<CachedCatalogPage>.freshCatalogPage(
    cacheKey: String,
    nowMs: Long,
    maxAgeMs: Long = CATALOG_PAGE_MAX_AGE_MS,
): CachedCatalogPage? {
    val page = firstOrNull { entry -> entry.cacheKey == cacheKey } ?: return null
    if (page.items.isEmpty() || page.cachedAtMs <= 0L) return null
    val age = nowMs - page.cachedAtMs
    if (age !in 0L..maxAgeMs) return null
    return page
}

/**
 * The list with [page] kept for its catalog, newest first and capped at [limit].
 *
 * One page is kept per catalog: the earlier answer for the same catalog is dropped instead of
 * kept beside it, so returning to a shelf shows the answer it last showed.
 */
internal fun List<CachedCatalogPage>.withCatalogPage(
    page: CachedCatalogPage,
    limit: Int = CATALOG_PAGE_CACHE_LIMIT,
): List<CachedCatalogPage> {
    if (page.items.isEmpty() || page.cacheKey.isBlank()) return this
    val others = filterNot { entry -> entry.cacheKey == page.cacheKey }
    return (listOf(page) + others).take(limit.coerceAtLeast(1))
}

/**
 * The key a catalog's kept page is stored under: what the request asks for, and whether titles
 * not yet released were filtered out. Two targets that ask a different catalog, a different genre
 * or a different filter never share an answer.
 */
internal fun catalogPageCacheKey(
    target: CatalogTarget,
    hideUnreleasedContent: Boolean,
): String {
    val targetKey = when (target) {
        is CatalogTarget.Addon ->
            "addon|${target.manifestUrl}|${target.contentType}|" +
                "${target.catalogId}|${target.genre.orEmpty()}"
        is CatalogTarget.Server ->
            "server|${target.connectionId}|${target.libraryId.orEmpty()}|" +
                "${target.contentType}|${target.collectionId.orEmpty()}"
        is CatalogTarget.CollectionSource ->
            "collection|${target.collectionId}|${target.folderId}|" +
                "${target.sourceKey}|${target.contentType}"
        is CatalogTarget.Library ->
            "library|${target.contentType}|${target.sectionType}|${target.sortOption.name}"
    }
    return "$targetKey|unreleased=$hideUnreleasedContent"
}
