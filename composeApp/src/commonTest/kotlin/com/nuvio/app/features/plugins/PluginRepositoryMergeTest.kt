package com.nuvio.app.features.plugins

import kotlin.test.Test
import kotlin.test.assertEquals

class PluginRepositoryMergeTest {
    private val repositoryUrl = "https://providers.example/manifest.json"

    @Test
    fun temporarilyUnavailableDeclaredScraperKeepsItsLastKnownCodeAndManifestOrder() {
        val oldFirst = scraper(id = "first", code = "known-good-first")
        val oldSecond = scraper(id = "second", code = "stale-second")
        val refreshedSecond = scraper(id = "second", code = "fresh-second", version = "2")
        val removed = scraper(id = "removed", code = "removed-code")

        val merged = mergeRepositoryScrapers(
            repositoryUrl = repositoryUrl,
            declaredScraperIds = listOf(oldFirst.id, oldSecond.id),
            refreshedScrapers = listOf(refreshedSecond),
            previousScrapers = listOf(oldFirst, oldSecond, removed),
        )

        assertEquals(listOf(oldFirst, refreshedSecond), merged)
    }

    @Test
    fun failedNewScraperIsNotInventedAndRemovedScraperIsNotRetained() {
        val old = scraper(id = "removed", code = "old-code")

        val merged = mergeRepositoryScrapers(
            repositoryUrl = repositoryUrl,
            declaredScraperIds = listOf("${repositoryUrl}:new"),
            refreshedScrapers = emptyList(),
            previousScrapers = listOf(old),
        )

        assertEquals(emptyList(), merged)
    }

    private fun scraper(
        id: String,
        code: String,
        version: String = "1",
    ) = PluginScraper(
        id = "$repositoryUrl:$id",
        repositoryUrl = repositoryUrl,
        name = id,
        description = "",
        version = version,
        filename = "$id.js",
        supportedTypes = listOf("movie", "tv"),
        enabled = true,
        manifestEnabled = true,
        code = code,
    )
}
