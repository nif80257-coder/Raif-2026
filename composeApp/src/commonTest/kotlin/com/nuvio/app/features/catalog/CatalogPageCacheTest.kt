package com.nuvio.app.features.catalog

import com.nuvio.app.features.home.MetaPreview
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class CatalogPageCacheTest {
    private val item = MetaPreview(id = "tt0133093", type = "movie", name = "The Matrix")

    @Test
    fun aFreshPageIsReturnedInsideTheWindow() {
        val page = CachedCatalogPage(
            cacheKey = "addon|https://a.example|movie|top|",
            items = listOf(item),
            nextSkip = 100,
            cachedAtMs = 1_000L,
        )

        val kept = listOf(page).freshCatalogPage(
            cacheKey = page.cacheKey,
            nowMs = 1_000L + CATALOG_PAGE_MAX_AGE_MS,
        )

        assertNotNull(kept)
        assertEquals(100, kept.nextSkip)
    }

    @Test
    fun aPageOlderThanTheWindowIsNotReturned() {
        val page = CachedCatalogPage(
            cacheKey = "addon|https://a.example|movie|top|",
            items = listOf(item),
            nextSkip = null,
            cachedAtMs = 1_000L,
        )

        assertNull(
            listOf(page).freshCatalogPage(
                cacheKey = page.cacheKey,
                nowMs = 1_000L + CATALOG_PAGE_MAX_AGE_MS + 1,
            ),
        )
    }

    @Test
    fun aPageFromAnotherCatalogIsNotReturned() {
        val page = CachedCatalogPage(
            cacheKey = "addon|https://a.example|movie|top|",
            items = listOf(item),
            nextSkip = null,
            cachedAtMs = 1_000L,
        )

        assertNull(
            listOf(page).freshCatalogPage(
                cacheKey = "addon|https://b.example|movie|top|",
                nowMs = 2_000L,
            ),
        )
    }

    @Test
    fun anEmptyPageIsNeverShownAsTheHeadStart() {
        val page = CachedCatalogPage(
            cacheKey = "addon|https://a.example|movie|top|",
            items = emptyList(),
            nextSkip = null,
            cachedAtMs = 1_000L,
        )

        assertNull(listOf(page).freshCatalogPage(cacheKey = page.cacheKey, nowMs = 1_500L))
    }

    @Test
    fun aClockThatMovedBackwardsReadsThePageAsStale() {
        val page = CachedCatalogPage(
            cacheKey = "addon|https://a.example|movie|top|",
            items = listOf(item),
            nextSkip = null,
            cachedAtMs = 1_000_000L,
        )

        assertNull(listOf(page).freshCatalogPage(cacheKey = page.cacheKey, nowMs = 500_000L))
    }

    @Test
    fun keepingAPageReplacesTheSameCatalogAndCapsTheList() {
        val page = CachedCatalogPage(
            cacheKey = "a",
            items = listOf(item),
            nextSkip = null,
            cachedAtMs = 1_000L,
        )
        val replaced = CachedCatalogPage(
            cacheKey = "a",
            items = listOf(item, item.copy(id = "tt0068646", name = "The Godfather")),
            nextSkip = 100,
            cachedAtMs = 2_000L,
        )

        val kept = listOf(page, CachedCatalogPage(cacheKey = "b", items = listOf(item), nextSkip = null, cachedAtMs = 900L))
            .withCatalogPage(replaced, limit = 2)

        assertEquals(2, kept.size)
        assertEquals(replaced, kept.first())
        assertEquals(listOf("a", "b"), kept.map { it.cacheKey })
    }

    @Test
    fun aPageWithNoItemsIsNotKept() {
        val kept = listOf<CachedCatalogPage>().withCatalogPage(
            CachedCatalogPage(cacheKey = "a", items = emptyList(), nextSkip = null, cachedAtMs = 1_000L),
        )

        assertEquals(emptyList(), kept)
    }

    @Test
    fun twoTargetsThatAskADifferentGenreOrFilterHaveDifferentKeys() {
        val top = CatalogTarget.Addon(
            manifestUrl = "https://a.example/manifest.json",
            contentType = "movie",
            catalogId = "top",
        )

        assertNotEquals(
            catalogPageCacheKey(top, hideUnreleasedContent = false),
            catalogPageCacheKey(top.copy(genre = "Action"), hideUnreleasedContent = false),
        )
        assertNotEquals(
            catalogPageCacheKey(top, hideUnreleasedContent = false),
            catalogPageCacheKey(top, hideUnreleasedContent = true),
        )
    }
}
