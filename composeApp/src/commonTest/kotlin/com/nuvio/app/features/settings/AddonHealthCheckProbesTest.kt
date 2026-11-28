package com.nuvio.app.features.settings

import com.nuvio.app.features.addons.AddonManifest
import com.nuvio.app.features.addons.AddonResource
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The settings check asks a source for one known title. Asking outside what the manifest declares gets
 * a 404 from a healthy source, and the screen then says the source answers without links.
 */
class AddonHealthCheckProbesTest {
    @Test
    fun `a series only source is asked for a series stream`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "stream", types = listOf("series"), idPrefixes = listOf("tt")),
            ),
        )

        val probe = manifest.knownContentProbes().single { it.resource == "stream" }

        assertEquals("series", probe.type)
        assertEquals(AddonHealthCheckKnownVideoId, probe.videoId)
    }

    @Test
    fun `a subtitle source that serves series only is asked for series subtitles`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "subtitles", types = listOf("series"), idPrefixes = listOf("tt")),
            ),
        )

        val probe = manifest.knownContentProbes().single { it.resource == "subtitles" }

        assertEquals("series", probe.type)
    }

    @Test
    fun `a source that declares no stream resource is not asked for streams`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "catalog", types = listOf("movie"), idPrefixes = listOf("tt")),
            ),
        )

        assertTrue(manifest.knownContentProbes().none { it.resource == "stream" })
    }

    @Test
    fun `a source whose id prefixes exclude the probe id is not asked at all`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "stream", types = listOf("movie", "series"), idPrefixes = listOf("kitsu:")),
            ),
        )

        assertTrue(manifest.knownContentProbes().isEmpty())
    }

    @Test
    fun `a source that serves movies and series is asked for a movie`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "stream", types = listOf("movie", "series"), idPrefixes = listOf("tt")),
            ),
        )

        val probe = manifest.knownContentProbes().single { it.resource == "stream" }

        assertEquals("movie", probe.type)
    }

    @Test
    fun `the older stream resource name is still probed`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "streams", types = listOf("movie"), idPrefixes = listOf("tt")),
            ),
        )

        val probe = manifest.knownContentProbes().singleOrNull { it.resource == "stream" }

        assertEquals("movie", probe?.type)
    }

    @Test
    fun `a series only source leaves the other resource alone`() {
        val manifest = manifest(
            resources = listOf(
                AddonResource(name = "stream", types = listOf("series"), idPrefixes = listOf("tt")),
            ),
        )

        assertNull(manifest.knownContentProbes().firstOrNull { it.resource == "subtitles" })
    }

    private fun manifest(
        resources: List<AddonResource>,
        types: List<String> = listOf("movie", "series"),
        idPrefixes: List<String> = listOf("tt"),
    ): AddonManifest = AddonManifest(
        id = "org.example.probe",
        name = "Probe source",
        description = "",
        version = "1.0.0",
        resources = resources,
        types = types,
        idPrefixes = idPrefixes,
        transportUrl = "https://example.org/manifest.json",
    )
}
