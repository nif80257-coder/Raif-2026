package com.nuvio.app.features.addons

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AddonLiveSyncTest {

    @Test
    fun nothingSyncsWhileNoAddonIsEnabled() {
        assertFalse(shouldLiveSyncAddons(nowMs = 10 * ManifestLiveSyncIntervalMs, lastSyncAtMs = 0L, enabledCount = 0))
    }

    @Test
    fun aFirstRunWithNoRecordSyncsImmediately() {
        assertTrue(shouldLiveSyncAddons(nowMs = 10 * ManifestLiveSyncIntervalMs, lastSyncAtMs = 0L, enabledCount = 3))
    }

    @Test
    fun aSyncWaitsOneInterval() {
        val last = 1_000_000L

        assertFalse(shouldLiveSyncAddons(nowMs = last + ManifestLiveSyncIntervalMs - 1, lastSyncAtMs = last, enabledCount = 2))
        assertTrue(shouldLiveSyncAddons(nowMs = last + ManifestLiveSyncIntervalMs, lastSyncAtMs = last, enabledCount = 2))
        assertTrue(shouldLiveSyncAddons(nowMs = last + 4 * ManifestLiveSyncIntervalMs, lastSyncAtMs = last, enabledCount = 1))
    }

    @Test
    fun aClockThatMovedBackwardsWaits() {
        assertFalse(
            shouldLiveSyncAddons(
                nowMs = 1_000L,
                lastSyncAtMs = 1_000L + ManifestLiveSyncIntervalMs,
                enabledCount = 1,
            ),
        )
    }

    @Test
    fun directoryCacheNamesAreStableAndDistinct() {
        val name = addonDirectoryCacheName("https://source.example.org/manifest.json", "other", "directory")

        assertTrue(name.startsWith("addon_directory_"))
        assertTrue(name == addonDirectoryCacheName("https://source.example.org/manifest.json", "other", "directory"))
        assertFalse(name == addonDirectoryCacheName("https://source.example.org/manifest.json", "other", "other-directory"))
        assertFalse(name == addonDirectoryCacheName("https://other.example.org/manifest.json", "other", "directory"))
    }

    @Test
    fun concurrentDirectoryRevalidationsDoNotStartAnotherFetch() = runTest {
        val gate = AddonDirectoryRevalidationGate()
        val entered = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        var completedFetches = 0

        val first = launch {
            assertTrue(
                gate.runIfIdle {
                    entered.complete(Unit)
                    release.await()
                    completedFetches += 1
                },
            )
        }
        entered.await()

        assertFalse(gate.runIfIdle { completedFetches += 10 })
        release.complete(Unit)
        first.join()

        assertEquals(1, completedFetches)
    }

    @Test
    fun openingAnotherDirectoryWaitsForAnInFlightFetch() = runTest {
        val gate = AddonDirectoryRevalidationGate()
        val entered = CompletableDeferred<Unit>()
        val secondAttempting = CompletableDeferred<Unit>()
        val release = CompletableDeferred<Unit>()
        var secondFetchStarted = false

        val first = launch {
            gate.run {
                entered.complete(Unit)
                release.await()
            }
        }
        entered.await()
        val second = launch {
            secondAttempting.complete(Unit)
            gate.run { secondFetchStarted = true }
        }
        secondAttempting.await()

        assertFalse(secondFetchStarted)
        release.complete(Unit)
        first.join()
        second.join()

        assertTrue(secondFetchStarted)
    }

    @Test
    fun aLateFetchCannotReplaceAnotherCatalogFromTheSameSource() {
        val requested = AddonCatalogRef(type = "movie", id = "latest", name = "Latest")
        val active = AddonCatalogRef(type = "movie", id = "popular", name = "Popular")

        assertFalse(
            isActiveAddonDirectoryRequest(
                currentManifestUrl = "https://source.example/manifest.json",
                requestedManifestUrl = "https://source.example/manifest.json",
                activeManifestUrl = "https://source.example/manifest.json",
                requestedCatalog = requested,
                activeCatalog = active,
            ),
        )
        assertTrue(
            isActiveAddonDirectoryRequest(
                currentManifestUrl = "https://source.example/manifest.json",
                requestedManifestUrl = "https://source.example/manifest.json",
                activeManifestUrl = "https://source.example/manifest.json",
                requestedCatalog = requested,
                activeCatalog = requested,
            ),
        )
    }
}
