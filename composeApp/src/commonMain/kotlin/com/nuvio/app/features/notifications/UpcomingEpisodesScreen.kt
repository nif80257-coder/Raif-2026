package com.nuvio.app.features.notifications

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarToday
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.nuvio.app.core.format.formatReleaseDateForDisplay
import com.nuvio.app.core.ui.Chip
import com.nuvio.app.core.ui.NuvioLoadingIndicator
import com.nuvio.app.core.ui.NuvioScreen
import com.nuvio.app.core.ui.NuvioScreenHeader
import com.nuvio.app.core.ui.NuvioToastController
import com.nuvio.app.core.ui.nuvio
import com.nuvio.app.features.library.LibraryItem
import kotlinx.coroutines.launch
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.compose_player_episode_code_full
import nuvio.composeapp.generated.resources.upcoming_episodes_add_to_calendar
import nuvio.composeapp.generated.resources.upcoming_episodes_alerts_description
import nuvio.composeapp.generated.resources.upcoming_episodes_calendar_added
import nuvio.composeapp.generated.resources.upcoming_episodes_calendar_denied
import nuvio.composeapp.generated.resources.upcoming_episodes_calendar_failed
import nuvio.composeapp.generated.resources.upcoming_episodes_empty
import nuvio.composeapp.generated.resources.upcoming_episodes_title
import nuvio.composeapp.generated.resources.upcoming_grouping_date
import nuvio.composeapp.generated.resources.upcoming_grouping_show
import org.jetbrains.compose.resources.getString
import org.jetbrains.compose.resources.stringResource

@Composable
internal fun UpcomingEpisodesScreen(
    onBack: () -> Unit,
    onOpenSeries: (LibraryItem) -> Unit,
) {
    val uiState by UpcomingEpisodesRepository.uiState.collectAsStateWithLifecycle()
    val grouping by UpcomingEpisodesRepository.grouping.collectAsStateWithLifecycle()
    val followedShowAlerts by EpisodeReleaseNotificationsRepository.followedShowAlerts
        .collectAsStateWithLifecycle()
    LaunchedEffect(Unit) {
        EpisodeReleaseNotificationsRepository.ensureLoaded()
        UpcomingEpisodesRepository.refresh()
    }
    LaunchedEffect(uiState.isLoading, uiState.items) {
        if (!uiState.isLoading) {
            UpcomingEpisodesRepository.markSeen(uiState.items)
        }
    }
    val dateGroups = remember(uiState.items) { groupUpcomingEpisodesByDate(uiState.items) }
    val showGroups = remember(uiState.items) { groupUpcomingEpisodesByShow(uiState.items) }
    val hasEpisodes = uiState.items.isNotEmpty()
    val coroutineScope = rememberCoroutineScope()
    val addToCalendar: (UpcomingEpisode) -> Unit = { episode ->
        coroutineScope.launch {
            val message = when (addUpcomingEpisodeToCalendar(episode)) {
                CalendarEventAddResult.Added -> Res.string.upcoming_episodes_calendar_added
                CalendarEventAddResult.PermissionDenied -> Res.string.upcoming_episodes_calendar_denied
                CalendarEventAddResult.Failed -> Res.string.upcoming_episodes_calendar_failed
            }
            NuvioToastController.show(getString(message))
        }
    }

    NuvioScreen {
        stickyHeader {
            Column(modifier = Modifier.fillMaxWidth()) {
                NuvioScreenHeader(
                    title = stringResource(Res.string.upcoming_episodes_title),
                    onBack = onBack,
                )
                if (hasEpisodes) {
                    UpcomingGroupingSwitch(
                        grouping = grouping,
                        onGroupingChange = UpcomingEpisodesRepository::setGrouping,
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 10.dp),
                    )
                }
            }
        }

        if (uiState.isLoading && !hasEpisodes) {
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 48.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    NuvioLoadingIndicator()
                }
            }
        } else if (!hasEpisodes) {
            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 20.dp, vertical = 40.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = stringResource(Res.string.upcoming_episodes_empty),
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.nuvio.colors.textSecondary,
                    )
                }
            }
        } else {
            when (grouping) {
                UpcomingEpisodeGrouping.DATE -> {
                    dateGroups.forEach { (dateIso, episodes) ->
                        item(key = "upcoming-date:$dateIso") {
                            UpcomingGroupHeader(
                                title = formatReleaseDateForDisplay(dateIso),
                            )
                        }
                        items(
                            items = episodes,
                            key = { episode -> "${episode.series.type}:${episode.series.id}:${episode.episodeId}" },
                        ) { episode ->
                            UpcomingEpisodeAlertRow(
                                episode = episode,
                                alertsEnabled = followedShowAlerts[
                                    buildTrackedShowKey(episode.series.type, episode.series.id)
                                ] ?: true,
                                onOpenSeries = { onOpenSeries(episode.series) },
                                onAddToCalendar = { addToCalendar(episode) },
                            )
                        }
                    }
                }

                UpcomingEpisodeGrouping.SHOW -> {
                    showGroups.forEach { group ->
                        item(key = "upcoming-show:${group.series.type}:${group.series.id}") {
                            UpcomingGroupHeader(title = group.series.name)
                        }
                        items(
                            items = group.episodes,
                            key = { episode -> "${episode.series.type}:${episode.series.id}:${episode.episodeId}" },
                        ) { episode ->
                            UpcomingEpisodeAlertRow(
                                episode = episode,
                                alertsEnabled = followedShowAlerts[
                                    buildTrackedShowKey(episode.series.type, episode.series.id)
                                ] ?: true,
                                onOpenSeries = { onOpenSeries(episode.series) },
                                onAddToCalendar = { addToCalendar(episode) },
                                showSeriesName = false,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun UpcomingGroupingSwitch(
    grouping: UpcomingEpisodeGrouping,
    onGroupingChange: (UpcomingEpisodeGrouping) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Chip(
            label = stringResource(Res.string.upcoming_grouping_date),
            selected = grouping == UpcomingEpisodeGrouping.DATE,
            onClick = { onGroupingChange(UpcomingEpisodeGrouping.DATE) },
        )
        Chip(
            label = stringResource(Res.string.upcoming_grouping_show),
            selected = grouping == UpcomingEpisodeGrouping.SHOW,
            onClick = { onGroupingChange(UpcomingEpisodeGrouping.SHOW) },
        )
    }
}

@Composable
private fun UpcomingGroupHeader(
    title: String,
    modifier: Modifier = Modifier,
) {
    Text(
        text = title,
        modifier = modifier.padding(horizontal = 16.dp, vertical = 10.dp),
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.nuvio.colors.textPrimary,
        fontWeight = FontWeight.SemiBold,
    )
}

@Composable
private fun UpcomingEpisodeAlertRow(
    episode: UpcomingEpisode,
    alertsEnabled: Boolean,
    onOpenSeries: () -> Unit,
    onAddToCalendar: () -> Unit,
    showSeriesName: Boolean = true,
) {
    UpcomingEpisodeRow(
        episode = episode,
        alertsEnabled = alertsEnabled,
        onOpenSeries = onOpenSeries,
        onAlertsChanged = { enabled ->
            EpisodeReleaseNotificationsRepository.setFollowedShowNotificationsEnabled(
                contentType = episode.series.type,
                contentId = episode.series.id,
                enabled = enabled,
            )
        },
        onAddToCalendar = onAddToCalendar,
        showSeriesName = showSeriesName,
    )
}

@Composable
private fun UpcomingEpisodeRow(
    episode: UpcomingEpisode,
    alertsEnabled: Boolean,
    onOpenSeries: () -> Unit,
    onAlertsChanged: (Boolean) -> Unit,
    onAddToCalendar: () -> Unit,
    showSeriesName: Boolean = true,
) {
    val episodeCode = if (episode.seasonNumber != null && episode.episodeNumber != null) {
        stringResource(
            Res.string.compose_player_episode_code_full,
            episode.seasonNumber,
            episode.episodeNumber,
        )
    } else {
        null
    }
    val episodeLabel = listOfNotNull(episodeCode, episode.episodeTitle).joinToString(" • ")
    val primaryText = if (showSeriesName) {
        episode.series.name
    } else {
        episodeLabel.ifBlank { episode.series.name }
    }
    val secondaryText = if (showSeriesName) episodeLabel else ""
    val alertsDescription = stringResource(
        Res.string.upcoming_episodes_alerts_description,
        episode.series.name,
    )

    Surface(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clickable(onClick = onOpenSeries),
        shape = MaterialTheme.nuvio.shapes.compactCard,
        color = MaterialTheme.nuvio.colors.surfaceCard,
        border = BorderStroke(
            MaterialTheme.nuvio.borders.hairline,
            MaterialTheme.nuvio.colors.borderSubtle,
        ),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                Text(
                    text = primaryText,
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.nuvio.colors.textPrimary,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = if (showSeriesName) 1 else 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (secondaryText.isNotBlank()) {
                    Text(
                        text = secondaryText,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.nuvio.colors.textSecondary,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Text(
                    text = formatReleaseDateForDisplay(episode.releaseDateIso),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.nuvio.colors.textSecondary,
                )
            }
            IconButton(onClick = onAddToCalendar) {
                Icon(
                    imageVector = Icons.Rounded.CalendarToday,
                    contentDescription = stringResource(Res.string.upcoming_episodes_add_to_calendar),
                    tint = MaterialTheme.nuvio.colors.textSecondary,
                )
            }
            Switch(
                checked = alertsEnabled,
                onCheckedChange = onAlertsChanged,
                modifier = Modifier.semantics { contentDescription = alertsDescription },
            )
        }
    }
}
