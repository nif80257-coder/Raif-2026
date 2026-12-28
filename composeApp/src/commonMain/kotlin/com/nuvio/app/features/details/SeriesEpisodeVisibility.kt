package com.nuvio.app.features.details

import com.nuvio.app.features.watchprogress.WatchProgressEntry
import com.nuvio.app.features.watchprogress.buildPlaybackVideoId
import com.nuvio.app.features.watching.application.WatchingState

internal data class SeasonEpisodeDisplay(
    val episodes: List<MetaVideo>,
    val showsAllWatchedNote: Boolean,
)

/** Filters watched episodes out while keeping the next unwatched episode first. */
internal fun seasonEpisodesForDisplay(
    episodes: List<MetaVideo>,
    hideWatched: Boolean,
    isWatched: (MetaVideo) -> Boolean,
): SeasonEpisodeDisplay {
    if (!hideWatched) {
        return SeasonEpisodeDisplay(episodes = episodes, showsAllWatchedNote = false)
    }
    val visible = episodes.filterNot(isWatched)
    return SeasonEpisodeDisplay(
        episodes = visible,
        showsAllWatchedNote = episodes.isNotEmpty() && visible.isEmpty(),
    )
}

internal fun isEpisodeWatchedForDetails(
    meta: MetaDetails,
    episode: MetaVideo,
    watchedKeys: Set<String>,
    progressByVideoId: Map<String, WatchProgressEntry>,
): Boolean {
    val episodeVideoId = buildPlaybackVideoId(
        parentMetaId = meta.id,
        seasonNumber = episode.season,
        episodeNumber = episode.episode,
        fallbackVideoId = episode.id,
    )
    return progressByVideoId[episodeVideoId]?.isEffectivelyCompleted == true ||
        WatchingState.isEpisodeWatched(
            watchedKeys = watchedKeys,
            metaType = meta.type,
            metaId = meta.id,
            episode = episode,
        )
}
