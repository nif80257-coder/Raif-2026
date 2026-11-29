package com.nuvio.app.features.streams

import com.nuvio.app.features.servers.ServerStreamSource
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withTimeout
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.time.Duration.Companion.seconds

/**
 * What the source sheet waits for and what the sources hand it.
 *
 * The reader asks the batch for one answer per counted source, so a single answer that never
 * arrives leaves the sheet loading with no way out: the count and the delivery have to agree.
 */
class StreamLoadBatchDeliveryTest {

    @Test
    fun everySourceAnswerReachesTheReader() = runTest {
        val sources = (1..SOURCE_COUNT).map { index ->
            ServerStreamSource(
                addonId = "server:$index",
                addonName = "Server $index",
                preferred = false,
            ) {
                listOf(
                    StreamItem(
                        name = "1080p",
                        url = "https://example.com/$index.mkv",
                        addonName = "Server $index",
                        addonId = "server:$index",
                    ),
                )
            }
        }

        val batch = StreamListEngine.startLoading(
            scope = this,
            type = "movie",
            videoId = "tt1000001",
            season = null,
            episode = null,
            forceRefresh = true,
            reuseFreshPayloads = false,
            streamAddons = emptyList(),
            pluginProviderGroups = emptyList(),
            serverSources = sources,
            measuredSpeeds = emptyMap(),
            preferredRanksByAddonId = emptyMap(),
            profileId = 0,
            contentKey = "movie:tt1000001",
        )

        assertEquals(SOURCE_COUNT, batch.taskCount)

        var received = 0
        withTimeout(10.seconds) {
            while (received < batch.taskCount) {
                assertIs<StreamLoadCompletion.Addon>(batch.completions.receive())
                received += 1
            }
        }
        assertEquals(SOURCE_COUNT, received)
    }

    private companion object {
        /** One more than the sixty-four a `Channel.BUFFERED` holds. */
        const val SOURCE_COUNT = 65
    }
}
