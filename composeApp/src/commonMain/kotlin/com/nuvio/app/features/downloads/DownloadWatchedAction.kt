package com.nuvio.app.features.downloads

import com.nuvio.app.features.watched.WatchedItem
import com.nuvio.app.features.watched.WatchedRepository
import com.nuvio.app.features.watchprogress.WatchProgressRepository

/** The watched-history entry for a downloaded title: an episode entry for an episode, a movie entry otherwise. */
internal fun DownloadItem.toWatchedItem(): WatchedItem =
    WatchedItem(
        id = parentMetaId,
        type = parentMetaType,
        name = episodeTitle?.trim()?.takeIf { isEpisode && it.isNotBlank() } ?: title,
        poster = if (isEpisode) {
            episodeThumbnail ?: background ?: poster
        } else {
            poster ?: background
        },
        season = seasonNumber,
        episode = episodeNumber,
        videoId = videoId,
        markedAtEpochMs = 0L,
    )

/**
 * Toggles the title in the same watched store the details and Continue Watching screens read.
 * The saved playback position is cleared either way, as the details screen does.
 */
internal fun toggleDownloadedWatched(item: DownloadItem) {
    val watchedItem = item.toWatchedItem()
    WatchedRepository.ensureLoaded()
    val isCurrentlyWatched = isWatchedDownload(
        type = item.parentMetaType,
        id = item.parentMetaId,
        seasonNumber = item.seasonNumber,
        episodeNumber = item.episodeNumber,
        watchedKeys = WatchedRepository.uiState.value.watchedKeys,
        fullyWatchedSeriesKeys = WatchedRepository.fullyWatchedSeriesKeys.value,
    )
    if (isCurrentlyWatched) {
        if (item.isEpisode) {
            val seriesMarker = WatchedItem(
                id = item.parentMetaId,
                type = item.parentMetaType,
                name = item.title,
                markedAtEpochMs = 0L,
            )
            WatchedRepository.unmarkWatched(listOf(watchedItem, seriesMarker))
            WatchedRepository.updateFullyWatchedSeries(
                id = item.parentMetaId,
                type = item.parentMetaType,
                isFullyWatched = false,
            )
        } else {
            WatchedRepository.unmarkWatched(watchedItem)
        }
    } else {
        WatchedRepository.markWatched(watchedItem)
    }
    WatchProgressRepository.removeProgress(
        contentId = item.parentMetaId,
        seasonNumber = item.seasonNumber,
        episodeNumber = item.episodeNumber,
    )
}
