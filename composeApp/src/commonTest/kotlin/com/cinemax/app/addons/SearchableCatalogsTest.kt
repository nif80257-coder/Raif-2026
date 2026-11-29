package com.cinemax.app.addons

import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * Search asks only the catalogues that declare a `search` extra. Reading the
 * current `extra` list alone left every addon that still publishes the legacy
 * `extraSupported` field out of the search, which is most of the older ones.
 */
class SearchableCatalogsTest {
    private fun addon(vararg catalogs: StremioCatalog) = InstalledAddon(
        manifestUrl = "https://example.com/manifest.json",
        id = "example",
        name = "Example",
        version = "1.0.0",
        installedAtEpochMillis = 0,
        resources = listOf("catalog"),
        types = listOf("movie", "series"),
        catalogs = catalogs.toList()
    )

    @Test
    fun aLegacyExtraSupportedCatalogIsSearchable() {
        val addon = addon(
            StremioCatalog(type = "movie", id = "top", name = "Top", extraSupported = listOf("search"))
        )
        assertEquals(listOf("top"), searchableCatalogs(addon, "movie").map { it.id })
    }

    @Test
    fun aCurrentExtraCatalogIsSearchable() {
        val addon = addon(
            StremioCatalog(
                type = "movie",
                id = "top",
                extra = listOf(StremioExtra(name = "search", isRequired = true))
            )
        )
        assertEquals(listOf("top"), searchableCatalogs(addon, "movie").map { it.id })
    }

    @Test
    fun aCatalogWithoutSearchAndAnotherTypeAreLeftOut() {
        val addon = addon(
            StremioCatalog(type = "movie", id = "year", extraSupported = listOf("skip")),
            StremioCatalog(type = "series", id = "shows", extraSupported = listOf("search"))
        )
        assertEquals(emptyList(), searchableCatalogs(addon, "movie").map { it.id })
        assertEquals(listOf("shows"), searchableCatalogs(addon, "series").map { it.id })
    }
}
