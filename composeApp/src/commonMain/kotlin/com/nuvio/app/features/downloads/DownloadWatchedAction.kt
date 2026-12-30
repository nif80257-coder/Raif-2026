package com.nuvio.app.features.downloads

import com.nuvio.app.features.watched.WatchedItem
import com.nuvio.app.features.watched.WatchedRepository
import com.nuvio.app.features.watchprogress.WatchProgressRepository

/** The watched-history entry for a downloaded episode; movie rows have no per-episode entry. */
internal fun DownloadItem.toWatchedItem(): WatchedItem? {
    if (!isEpisode) return null
    return WatchedItem(
        id = parentMetaId,
        type = parentMetaType,
        name = episodeTitle?.trim()?.takeIf { it.isNotBlank() } ?: title,
        poster = episodeThumbnail ?: background ?: poster,
        season = seasonNumber,
        episode = episodeNumber,
        videoId = videoId,
        markedAtEpochMs = 0L,
    )
}

/**
 * Toggles the episode in the same watched store the details and Continue Watching screens read.
 * The episode's saved playback position is cleared either way, as the details screen does.
 */
internal fun toggleDownloadedEpisodeWatched(item: DownloadItem) {
    val watchedItem = item.toWatchedItem() ?: return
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
        WatchedRepository.markWatched(watchedItem)
    }
    WatchProgressRepository.removeProgress(
        contentId = item.parentMetaId,
        seasonNumber = item.seasonNumber,
        episodeNumber = item.episodeNumber,
    )
}
