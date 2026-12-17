package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class AddonSourceSettingsCopyTest {

    private fun addon(
        url: String,
        manifestName: String,
        userSetName: String? = null,
    ) = ManagedAddon(
        manifestUrl = url,
        manifest = AddonManifest(
            id = manifestName,
            name = manifestName,
            description = "",
            version = "1.0.0",
            resources = emptyList(),
            types = emptyList(),
            transportUrl = url,
        ),
        userSetName = userSetName,
    )

    private val first = addon("https://one.example/manifest.json", "One")
    private val second = addon("https://two.example/manifest.json", "Two")
    private val third = addon("https://three.example/manifest.json", "Three")

    @Test
    fun sharedSourcesTakeTheSourceOrderAndTheRestStayAtTheEnd() {
        val copied = copiedSourceSettings(
            active = listOf(first, second, third),
            sourceOrder = listOf(third.manifestUrl, first.manifestUrl),
            sourceNames = emptyMap(),
        )

        assertEquals(listOf(third, first, second), copied)
    }

    @Test
    fun aSharedSourceTakesTheNameFromTheSourceProfile() {
        val copied = copiedSourceSettings(
            active = listOf(first, second),
            sourceOrder = listOf(first.manifestUrl, second.manifestUrl),
            sourceNames = mapOf(first.manifestUrl to "Movies", second.manifestUrl to "Series"),
        )

        assertEquals("Movies", copied[0].userSetName)
        assertEquals("Series", copied[1].userSetName)
    }

    @Test
    fun aNameEqualToTheManifestNameClearsTheCustomName() {
        val renamed = addon(first.manifestUrl, "One", userSetName = "My One")
        val copied = copiedSourceSettings(
            active = listOf(renamed),
            sourceOrder = listOf(first.manifestUrl),
            sourceNames = mapOf(first.manifestUrl to "One"),
        )

        assertNull(copied.single().userSetName)
    }

    @Test
    fun aSharedSourceWithNoNameInTheSourceProfileLosesItsOldName() {
        val renamed = addon(first.manifestUrl, "One", userSetName = "My One")
        val copied = copiedSourceSettings(
            active = listOf(renamed),
            sourceOrder = listOf(first.manifestUrl),
            sourceNames = emptyMap(),
        )

        assertNull(copied.single().userSetName)
    }

    @Test
    fun aSourceOnlyThisProfileHasKeepsItsOwnName() {
        val shared = addon(first.manifestUrl, "One", userSetName = "Old One")
        val own = addon(second.manifestUrl, "Two", userSetName = "Mine")
        val copied = copiedSourceSettings(
            active = listOf(shared, own),
            sourceOrder = listOf(first.manifestUrl),
            sourceNames = mapOf(first.manifestUrl to "New One"),
        )

        assertEquals("New One", copied[0].userSetName)
        assertEquals("Mine", copied[1].userSetName)
    }

    @Test
    fun aSourceTheProfileDoesNotHaveIsIgnored() {
        val copied = copiedSourceSettings(
            active = listOf(first),
            sourceOrder = listOf(third.manifestUrl, first.manifestUrl),
            sourceNames = mapOf(third.manifestUrl to "Three"),
        )

        assertEquals(listOf(first), copied)
    }

    @Test
    fun aProfileWithNoStoredOrderLeavesTheListAsItIs() {
        val active = listOf(first, second)
        val copied = copiedSourceSettings(active = active, sourceOrder = emptyList(), sourceNames = emptyMap())

        assertEquals(active, copied)
    }

    @Test
    fun anEmptyInstalledListStaysEmpty() {
        val copied = copiedSourceSettings(
            active = emptyList(),
            sourceOrder = listOf(first.manifestUrl),
            sourceNames = mapOf(first.manifestUrl to "Movies"),
        )

        assertEquals(emptyList(), copied)
    }
}
