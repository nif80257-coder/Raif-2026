package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class DownloadCleanupPolicyTest {
    private val movieWatched = "movie:tt100:-1:-1"
    private val episodeWatched = "series:tt200:1:2"
    private val seriesFullyWatched = "series:tt300:-1:-1"

    @Test
    fun movieIsWatchedByItsKeyOnly() {
        assertTrue(
            isWatchedDownload(
                type = "movie",
                id = "tt100",
                seasonNumber = null,
                episodeNumber = null,
                watchedKeys = setOf(movieWatched),
                fullyWatchedSeriesKeys = emptySet(),
            ),
        )
        assertFalse(
            isWatchedDownload(
                type = "movie",
                id = "tt101",
                seasonNumber = null,
                episodeNumber = null,
                watchedKeys = setOf(movieWatched),
                fullyWatchedSeriesKeys = emptySet(),
            ),
        )
    }

    @Test
    fun episodeIsWatchedByItsEpisodeOrByItsWholeSeries() {
        assertTrue(
            isWatchedDownload(
                type = "series",
                id = "tt200",
                seasonNumber = 1,
                episodeNumber = 2,
                watchedKeys = setOf(episodeWatched),
                fullyWatchedSeriesKeys = emptySet(),
            ),
        )
        assertFalse(
            isWatchedDownload(
                type = "series",
                id = "tt200",
                seasonNumber = 1,
                episodeNumber = 3,
                watchedKeys = setOf(episodeWatched),
                fullyWatchedSeriesKeys = emptySet(),
            ),
        )
        assertTrue(
            isWatchedDownload(
                type = "series",
                id = "tt300",
                seasonNumber = 2,
                episodeNumber = 5,
                watchedKeys = emptySet(),
                fullyWatchedSeriesKeys = setOf(seriesFullyWatched),
            ),
        )
    }
}
