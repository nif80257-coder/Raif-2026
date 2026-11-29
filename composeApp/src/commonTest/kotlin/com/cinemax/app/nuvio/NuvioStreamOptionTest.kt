package com.cinemax.app.nuvio

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * A Nuvio provider answers with a direct link or with a torrent hash. Both are
 * kept: a source that only had a hash used to be dropped, so every peer-to-peer
 * provider looked like it found nothing at all.
 */
class NuvioStreamOptionTest {
    private val provider = NuvioProviderEntry(
        providerKey = "repo#one",
        repositoryName = "Repo",
        repository = InstalledNuvioRepository(
            manifestUrl = "https://example.com/manifest.json",
            name = "Repo",
            installedAtEpochMillis = 0
        ),
        descriptor = NuvioScraperDescriptor(id = "one", name = "One", filename = "one.js")
    )

    @Test
    fun aDirectLinkKeepsItsHeadersAndSize() {
        val option = nuvioStreamOption(
            provider,
            NuvioStream(
                url = "https://cdn.example/film.mp4",
                name = "1080p",
                size = "1.4 GB",
                headers = mapOf("Referer" to "https://example.com")
            )
        )
        assertNotNull(option)
        assertEquals("https://cdn.example/film.mp4", option.stream.url)
        assertEquals("1.4 GB", option.stream.behaviorHints.videoSizeLabel)
        assertEquals(
            "https://example.com",
            option.stream.behaviorHints.proxyHeaders?.request?.get("Referer")
        )
        assertNull(option.stream.infoHash)
    }

    @Test
    fun aTorrentAnswerIsKeptWithItsHashAndFileIndex() {
        val option = nuvioStreamOption(
            provider,
            NuvioStream(
                infoHash = "c3da9a3dc2ce14d0d4fc0e87d1b2023502f8dcd6",
                fileIdx = 2,
                title = "2160p"
            )
        )
        assertNotNull(option)
        assertNull(option.stream.url)
        assertEquals("c3da9a3dc2ce14d0d4fc0e87d1b2023502f8dcd6", option.stream.infoHash)
        assertEquals(2, option.stream.fileIdx)
        assertTrue(option.stream.title.orEmpty().contains("P2P"))
    }

    @Test
    fun aRowWithNeitherLinkNorHashIsDropped() {
        assertNull(nuvioStreamOption(provider, NuvioStream(name = "nothing")))
        assertNull(nuvioStreamOption(provider, NuvioStream(url = "  ", infoHash = " ")))
    }
}
