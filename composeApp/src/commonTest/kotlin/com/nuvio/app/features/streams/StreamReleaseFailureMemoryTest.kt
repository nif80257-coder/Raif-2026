package com.nuvio.app.features.streams

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * The release that failed to open is rested for a day and moved down the list, never hidden.
 *
 * A day keeps the link from being offered again in the session it died in; after it, the same file
 * is offered again, because the failure is usually the link a source mints rather than the file.
 */
class StreamReleaseFailureMemoryTest {

    private fun stream(
        label: String,
        url: String,
        fileName: String? = null,
    ) = StreamItem(
        name = label,
        url = url,
        addonName = "Addon",
        addonId = "addon:a",
        behaviorHints = StreamBehaviorHints(filename = fileName),
    )

    @Test
    fun `a release that failed inside the day is rested`() {
        val failedAtMs = 1_000_000L

        assertTrue(releaseFailureIsRested(failedAtMs = failedAtMs, nowMs = failedAtMs + 60_000L))
        assertTrue(
            releaseFailureIsRested(
                failedAtMs = failedAtMs,
                nowMs = failedAtMs + StreamReleaseFailureMemory.RestDurationMs - 1L,
            ),
        )
    }

    @Test
    fun `a release that failed a day ago is offered again`() {
        val failedAtMs = 1_000_000L

        assertFalse(
            releaseFailureIsRested(
                failedAtMs = failedAtMs,
                nowMs = failedAtMs + StreamReleaseFailureMemory.RestDurationMs,
            ),
        )
        assertFalse(
            releaseFailureIsRested(
                failedAtMs = failedAtMs,
                nowMs = failedAtMs + 5L * StreamReleaseFailureMemory.RestDurationMs,
            ),
        )
    }

    @Test
    fun `a failure stamped ahead of the clock is still rested`() {
        // The clock moved, the release did not recover: offering it first again repeats the failure.
        assertTrue(releaseFailureIsRested(failedAtMs = 2_000_000L, nowMs = 1_000_000L))
    }

    @Test
    fun `resting count only includes releases inside the rest window`() {
        val nowMs = 10_000_000L
        val stored = mapOf(
            "current" to nowMs - 60_000L,
            "expired" to nowMs - StreamReleaseFailureMemory.RestDurationMs,
            "future" to nowMs + 60_000L,
        )

        assertEquals(2, countRestedReleases(stored, nowMs))
        assertEquals(0, countRestedReleases(emptyMap(), nowMs))
    }

    @Test
    fun `a failed release moves below the copies that have not failed`() {
        val failed = stream(
            label = "1080p",
            url = "https://host-a/one.mkv",
            fileName = "Movie.Name.2024.1080p.WEB-DL.mkv",
        )
        val groups = listOf(
            AddonStreamGroup(
                addonName = "Addon",
                addonId = "addon:a",
                streams = listOf(
                    failed,
                    stream(
                        label = "720p",
                        url = "https://host-a/two.mkv",
                        fileName = "Movie.Name.2024.720p.WEB-DL.mkv",
                    ),
                    stream(
                        label = "4K",
                        url = "https://host-a/three.mkv",
                        fileName = "Movie.Name.2024.2160p.WEB-DL.mkv",
                    ),
                ),
            ),
        )

        val ordered = groups.withFailedReleasesLast(setOfNotNull(failed.releaseIdentityKey()))

        assertEquals(
            listOf("720p", "4K", "1080p"),
            ordered.single().streams.map { stream -> stream.streamLabel },
        )
    }

    @Test
    fun `a group without a failed release keeps its order and nothing is dropped`() {
        val groups = listOf(
            AddonStreamGroup(
                addonName = "Addon",
                addonId = "addon:a",
                streams = listOf(
                    stream(label = "4K", url = "https://host-a/three.mkv"),
                    stream(label = "720p", url = "https://host-a/two.mkv"),
                ),
            ),
        )

        assertEquals(groups, groups.withFailedReleasesLast(emptySet()))
    }
}
