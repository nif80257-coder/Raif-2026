package com.nuvio.app.features.player

import com.nuvio.app.features.streams.StreamBehaviorHints
import com.nuvio.app.features.streams.StreamItem
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class PlayerBrokenSourceSelectionTest {
    @Test
    fun theNextSourceIsTheRowBelowTheBrokenOne() {
        val first = stream("a", release = "alpha.mkv")
        val second = stream("b", release = "beta.mkv")
        val third = stream("c", release = "gamma.mkv")

        val next = nextSourceAfterBrokenStream(
            streams = listOf(first, second, third),
            broken = second,
            failedReleaseKeys = setOf("file:beta.mkv"),
            selectable = { true },
        )

        assertEquals(third, next)
    }

    @Test
    fun copiesOfTheFailedReleaseAndUnplayableRowsAreSkipped() {
        val broken = stream("broken", release = "alpha.mkv")
        val copy = stream("copy", release = "alpha.mkv")
        val unplayable = stream("unplayable", release = "beta.mkv", url = null)
        val playable = stream("playable", release = "gamma.mkv")

        val next = nextSourceAfterBrokenStream(
            streams = listOf(broken, copy, unplayable, playable),
            broken = broken,
            failedReleaseKeys = setOf("file:alpha.mkv"),
            selectable = { it.playableDirectUrl != null },
        )

        assertEquals(playable, next)
    }

    @Test
    fun rowsAboveTheBrokenOneAreTriedWhenNothingIsBelow() {
        val first = stream("a", release = "alpha.mkv")
        val second = stream("b", release = "beta.mkv")

        val next = nextSourceAfterBrokenStream(
            streams = listOf(first, second),
            broken = second,
            failedReleaseKeys = setOf("file:beta.mkv"),
            selectable = { true },
        )

        assertEquals(first, next)
    }

    @Test
    fun noOtherSourceReturnsNull() {
        val only = stream("a", release = "alpha.mkv")
        val unplayable = stream("b", release = "beta.mkv", url = null)

        assertNull(
            nextSourceAfterBrokenStream(
                streams = listOf(only, unplayable),
                broken = only,
                failedReleaseKeys = setOf("file:alpha.mkv"),
                selectable = { it.playableDirectUrl != null },
            ),
        )
        assertNull(
            nextSourceAfterBrokenStream(
                streams = emptyList(),
                broken = only,
                failedReleaseKeys = emptySet(),
                selectable = { true },
            ),
        )
    }

    private fun stream(
        id: String,
        release: String,
        url: String? = "https://example.org/$id.mp4",
    ) = StreamItem(
        name = "Source $id",
        url = url,
        addonName = "Provider",
        addonId = "addon:$id",
        behaviorHints = StreamBehaviorHints(filename = release),
    )
}
