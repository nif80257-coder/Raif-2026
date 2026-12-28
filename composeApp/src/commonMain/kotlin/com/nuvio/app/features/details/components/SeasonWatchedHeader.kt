package com.nuvio.app.features.details.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.nuvio.app.core.ui.NuvioActionLabel
import com.nuvio.app.core.ui.NuvioStatusModal
import com.nuvio.app.features.details.MetaDetails
import com.nuvio.app.features.details.MetaVideo
import com.nuvio.app.features.watchprogress.CurrentDateProvider
import com.nuvio.app.features.watchprogress.WatchProgressEntry
import com.nuvio.app.features.watchprogress.buildPlaybackVideoId
import com.nuvio.app.features.watched.releasedEpisodesForSeason
import com.nuvio.app.features.watching.application.WatchingActions
import com.nuvio.app.features.watching.application.WatchingState
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.action_cancel
import nuvio.composeapp.generated.resources.details_season_all_watched
import nuvio.composeapp.generated.resources.episode_mark_unwatched
import nuvio.composeapp.generated.resources.episode_mark_watched
import nuvio.composeapp.generated.resources.season_unwatched_confirm_message
import nuvio.composeapp.generated.resources.season_unwatched_confirm_title
import nuvio.composeapp.generated.resources.season_watched_confirm_message
import nuvio.composeapp.generated.resources.season_watched_confirm_title
import org.jetbrains.compose.resources.stringResource

@Composable
internal fun SeasonHeaderWithWatchedAction(
    meta: MetaDetails,
    seasonNumber: Int?,
    title: String,
    watchedKeys: Set<String>,
    progressByVideoId: Map<String, WatchProgressEntry>,
    showsAllWatchedNote: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val todayIsoDate = CurrentDateProvider.todayIsoDate()
    val seasonEpisodes = remember(meta, seasonNumber, todayIsoDate) {
        meta.releasedEpisodesForSeason(seasonNumber, todayIsoDate)
    }
    val isSeasonWatched = remember(seasonEpisodes, watchedKeys, progressByVideoId) {
        seasonEpisodes.isNotEmpty() && seasonEpisodes.all { episode ->
            isSeasonEpisodeWatched(
                meta = meta,
                episode = episode,
                watchedKeys = watchedKeys,
                progressByVideoId = progressByVideoId,
            )
        }
    }
    SeasonWatchedHeader(
        title = title,
        isSeasonWatched = isSeasonWatched,
        showAction = meta.type.isSeriesLikeType() && seasonEpisodes.isNotEmpty(),
        showsAllWatchedNote = showsAllWatchedNote,
        onMarkWatched = {
            WatchingActions.toggleSeasonWatched(
                meta = meta,
                episodes = seasonEpisodes,
                areCurrentlyWatched = false,
            )
        },
        onMarkUnwatched = {
            WatchingActions.toggleSeasonWatched(
                meta = meta,
                episodes = seasonEpisodes,
                areCurrentlyWatched = true,
            )
        },
        modifier = modifier,
    )
}

@Composable
private fun SeasonWatchedHeader(
    title: String,
    isSeasonWatched: Boolean,
    showAction: Boolean,
    showsAllWatchedNote: Boolean,
    onMarkWatched: () -> Unit,
    onMarkUnwatched: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var showConfirmation by remember { mutableStateOf(false) }
    BoxWithConstraints(modifier = modifier.fillMaxWidth()) {
        val titleSize = if (maxWidth >= 720.dp) 22.sp else 20.sp
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = title,
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.titleLarge.copy(
                        fontSize = titleSize,
                        fontWeight = FontWeight.SemiBold,
                    ),
                    color = MaterialTheme.colorScheme.onBackground,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (showAction) {
                    NuvioActionLabel(
                        text = stringResource(
                            if (isSeasonWatched) {
                                Res.string.episode_mark_unwatched
                            } else {
                                Res.string.episode_mark_watched
                            },
                        ),
                        onClick = { showConfirmation = true },
                    )
                }
            }
            if (showsAllWatchedNote) {
                Text(
                    text = stringResource(Res.string.details_season_all_watched),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
    if (showConfirmation) {
        val markingUnwatched = isSeasonWatched
        NuvioStatusModal(
            isVisible = true,
            title = stringResource(
                if (markingUnwatched) {
                    Res.string.season_unwatched_confirm_title
                } else {
                    Res.string.season_watched_confirm_title
                },
                title,
            ),
            message = stringResource(
                if (markingUnwatched) {
                    Res.string.season_unwatched_confirm_message
                } else {
                    Res.string.season_watched_confirm_message
                },
                title,
            ),
            confirmText = stringResource(
                if (markingUnwatched) {
                    Res.string.episode_mark_unwatched
                } else {
                    Res.string.episode_mark_watched
                },
            ),
            dismissText = stringResource(Res.string.action_cancel),
            onConfirm = {
                showConfirmation = false
                if (markingUnwatched) onMarkUnwatched() else onMarkWatched()
            },
            onDismiss = { showConfirmation = false },
        )
    }
}

private fun isSeasonEpisodeWatched(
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

private fun String.isSeriesLikeType(): Boolean =
    trim().lowercase() in setOf("series", "show", "tv", "tvshow")
