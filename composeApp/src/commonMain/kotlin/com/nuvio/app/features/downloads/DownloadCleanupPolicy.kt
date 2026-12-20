package com.nuvio.app.features.downloads

import com.nuvio.app.features.watched.watchedItemKeys

/**
 * The completed downloads whose title is already watched, so the cleanup sheet can offer them.
 *
 * An episode counts when that episode is watched, or when the whole series is marked watched.
 * An in-progress download and an unwatched title are never returned.
 */
internal fun watchedCompletedDownloadItems(
    items: List<DownloadItem>,
    watchedKeys: Set<String>,
    fullyWatchedSeriesKeys: Set<String>,
): List<DownloadItem> = items.filter { item ->
    item.status == DownloadStatus.Completed &&
        isWatchedDownload(
            type = item.parentMetaType,
            id = item.parentMetaId,
            seasonNumber = item.seasonNumber,
            episodeNumber = item.episodeNumber,
            watchedKeys = watchedKeys,
            fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
        )
}

internal fun isWatchedDownload(
    type: String,
    id: String,
    seasonNumber: Int?,
    episodeNumber: Int?,
    watchedKeys: Set<String>,
    fullyWatchedSeriesKeys: Set<String>,
): Boolean {
    val itemKeys = watchedItemKeys(
        type = type,
        id = id,
        season = seasonNumber,
        episode = episodeNumber,
    )
    if (itemKeys.any(watchedKeys::contains)) return true
    if (seasonNumber == null || episodeNumber == null) return false
    val seriesKeys = watchedItemKeys(type = type, id = id)
    return seriesKeys.any(watchedKeys::contains) ||
        seriesKeys.any(fullyWatchedSeriesKeys::contains)
}
