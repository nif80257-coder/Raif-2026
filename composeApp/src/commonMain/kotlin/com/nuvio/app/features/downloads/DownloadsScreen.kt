package com.nuvio.app.features.downloads

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.CheckCircleOutline
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Sort
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.nuvio.app.core.i18n.localizedByteUnit
import com.nuvio.app.core.share.PlatformShare
import com.nuvio.app.core.ui.Menu
import com.nuvio.app.core.ui.MenuItem
import com.nuvio.app.core.ui.NuvioScreen
import com.nuvio.app.core.ui.NuvioScreenHeader
import com.nuvio.app.core.ui.NuvioStatusModal
import com.nuvio.app.core.ui.NuvioToastController
import com.nuvio.app.core.ui.nuvio
import com.nuvio.app.features.watched.WatchedRepository
import nuvio.composeapp.generated.resources.*
import org.jetbrains.compose.resources.stringResource

@Composable
fun DownloadsScreen(
    onBack: () -> Unit,
    onOpenDownload: (DownloadItem) -> Unit,
    initialShowId: String? = null,
    onNavigateToShow: ((showId: String, title: String) -> Unit)? = null,
    onBackFromShow: (() -> Unit)? = null,
) {
    val uiState by remember {
        DownloadsRepository.ensureLoaded()
        DownloadsRepository.uiState
    }.collectAsStateWithLifecycle()
    val wifiOnlyEnabled by remember {
        DownloadsRepository.wifiOnlyEnabled
    }.collectAsStateWithLifecycle()
    val notifyOnCompleteEnabled by remember {
        DownloadsRepository.notifyOnCompleteEnabled
    }.collectAsStateWithLifecycle()
    val notifyOnCompleteError by remember {
        DownloadsRepository.notifyOnCompleteError
    }.collectAsStateWithLifecycle()
    val sortOption by remember {
        DownloadsRepository.downloadSortOrder
    }.collectAsStateWithLifecycle()
    val watchedUiState by remember {
        WatchedRepository.ensureLoaded()
        WatchedRepository.uiState
    }.collectAsStateWithLifecycle()
    val fullyWatchedSeriesKeys by remember {
        WatchedRepository.fullyWatchedSeriesKeys
    }.collectAsStateWithLifecycle()
    LaunchedEffect(uiState.completedItems.size) {
        DownloadsRepository.markCompletedSeen()
    }

    var selectedShowId by rememberSaveable(initialShowId) { mutableStateOf(initialShowId) }
    var searchQuery by remember { mutableStateOf("") }
    var downloadPendingDeletionId by rememberSaveable { mutableStateOf<String?>(null) }
    var showSettings by rememberSaveable { mutableStateOf(false) }
    var showSortMenu by remember { mutableStateOf(false) }
    var showCleanupSheet by rememberSaveable { mutableStateOf(false) }
    var cleanupPendingIds by remember { mutableStateOf<List<String>?>(null) }
    var freeSpaceBytes by remember { mutableStateOf<Long?>(null) }
    val openDownloadsDirectoryFailedText = stringResource(Res.string.downloads_open_directory_failed)

    val completedBytes = remember(uiState.items) {
        totalDownloadBytes(uiState.completedItems)
    }
    val bulkControl = remember(uiState.items) { bulkDownloadControl(uiState.items) }
    val searchActive = searchQuery.isNotBlank()
    val filteredItems = remember(uiState.items, searchQuery) {
        filterDownloadedItems(uiState.items, searchQuery)
    }
    val watchedCleanupItems = remember(
        uiState.items,
        watchedUiState.watchedKeys,
        fullyWatchedSeriesKeys,
    ) {
        watchedCompletedDownloadItems(
            items = uiState.items,
            watchedKeys = watchedUiState.watchedKeys,
            fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
        )
    }
    LaunchedEffect(uiState.items.size, completedBytes) {
        freeSpaceBytes = DownloadsDeviceStorage.freeSpaceBytes()
    }
    val storageSummary = if (selectedShowId == null) {
        stringResource(
            Res.string.downloads_storage_summary,
            formatBytes(completedBytes),
            freeSpaceBytes?.let(::formatBytes) ?: "—",
        )
    } else {
        null
    }
    val downloadsSummary = if (uiState.items.isEmpty() || selectedShowId != null) {
        null
    } else {
        stringResource(
            Res.string.downloads_summary,
            uiState.activeItems.size,
            uiState.completedItems.size,
            formatBytes(completedBytes),
        )
    }

    val completedEpisodes = remember(uiState.items) {
        uiState.completedItems
            .filter { it.isEpisode }
            .sortedForSeriesDownloads()
    }

    val selectedShowTitle = remember(selectedShowId, completedEpisodes) {
        selectedShowId?.let { showId ->
            completedEpisodes.firstOrNull { it.parentMetaId == showId }?.title
        }
    }
    val selectedShowEpisodes = remember(selectedShowId, completedEpisodes) {
        selectedShowId?.let { showId ->
            completedEpisodes.filter { it.parentMetaId == showId }
        }.orEmpty()
    }
    val selectedShowBytes = remember(selectedShowEpisodes) {
        totalDownloadBytes(selectedShowEpisodes)
    }

    NuvioScreen {
        stickyHeader {
            Column(modifier = Modifier.fillMaxWidth()) {
                NuvioScreenHeader(
                    title = if (selectedShowId == null) {
                        stringResource(Res.string.compose_settings_root_downloads_title)
                    } else {
                        selectedShowTitle ?: stringResource(Res.string.downloads_show_downloads)
                    },
                    onBack = {
                        if (selectedShowId != null) {
                            onBackFromShow?.invoke() ?: run { selectedShowId = null }
                        } else {
                            onBack()
                        }
                    },
                    actions = {
                        if (selectedShowId == null && uiState.completedItems.isNotEmpty()) {
                            Box {
                                IconButton(onClick = { showSortMenu = true }) {
                                    Icon(
                                        imageVector = Icons.Rounded.Sort,
                                        contentDescription = stringResource(Res.string.downloads_sort_title),
                                    )
                                }
                                Menu(
                                    expanded = showSortMenu,
                                    onDismissRequest = { showSortMenu = false },
                                ) {
                                    DownloadSortOption.entries.forEach { option ->
                                        MenuItem(
                                            text = downloadSortOptionLabel(option),
                                            selected = option == sortOption,
                                            onClick = {
                                                showSortMenu = false
                                                DownloadsRepository.setDownloadSortOrder(option)
                                            },
                                        )
                                    }
                                }
                            }
                        }
                        IconButton(onClick = { showSettings = true }) {
                            Icon(
                                imageVector = Icons.Rounded.Settings,
                                contentDescription = stringResource(Res.string.downloads_settings_title),
                            )
                        }
                        IconButton(
                            onClick = {
                                if (!DownloadsPlatformDownloader.openDownloadsDirectory()) {
                                    NuvioToastController.show(openDownloadsDirectoryFailedText)
                                }
                            },
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Folder,
                                contentDescription = stringResource(Res.string.downloads_open_directory),
                            )
                        }
                    },
                )
                if (downloadsSummary != null) {
                    Text(
                        text = downloadsSummary,
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.nuvio.colors.textSecondary,
                    )
                }
                if (selectedShowId != null && selectedShowEpisodes.isNotEmpty()) {
                    Text(
                        text = stringResource(
                            Res.string.downloads_episode_count,
                            selectedShowEpisodes.size,
                        ) + " • " + formatBytes(selectedShowBytes),
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 8.dp),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.nuvio.colors.textSecondary,
                    )
                }
                if (storageSummary != null) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = 16.dp, end = 12.dp, bottom = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = storageSummary,
                            modifier = Modifier.weight(1f),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.nuvio.colors.textSecondary,
                        )
                        if (watchedCleanupItems.isNotEmpty()) {
                            TextButton(onClick = { showCleanupSheet = true }) {
                                Text(stringResource(Res.string.downloads_cleanup_action))
                            }
                        }
                    }
                }
                if (selectedShowId == null && bulkControl != null) {
                    DownloadsBulkControl(
                        state = bulkControl,
                        onPauseAll = DownloadsRepository::pauseActiveDownloads,
                        onResumeAll = DownloadsRepository::resumeAllPausedDownloads,
                        modifier = Modifier.padding(start = 4.dp, end = 16.dp, bottom = 4.dp),
                    )
                }
                if (selectedShowId == null && uiState.items.isNotEmpty()) {
                    DownloadsSearchField(
                        query = searchQuery,
                        onQueryChange = { searchQuery = it },
                        modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 10.dp),
                    )
                }
            }
        }

        if (selectedShowId == null) {
            downloadsRootContent(
                uiState = uiState.copy(items = filteredItems),
                isSearching = searchActive,
                sortOption = sortOption,
                watchedKeys = watchedUiState.watchedKeys,
                fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
                onOpenDownload = onOpenDownload,
                onOpenShow = { showId, title ->
                    onNavigateToShow?.invoke(showId, title) ?: run { selectedShowId = showId }
                },
                onDeleteDownload = { downloadPendingDeletionId = it },
            )
        } else {
            downloadsShowContent(
                showId = selectedShowId.orEmpty(),
                episodes = completedEpisodes,
                watchedKeys = watchedUiState.watchedKeys,
                fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
                onOpenDownload = onOpenDownload,
                onDeleteDownload = { downloadPendingDeletionId = it },
            )
        }
    }

    if (showSettings) {
        DownloadSettingsSheet(
            wifiOnlyEnabled = wifiOnlyEnabled,
            onWifiOnlyChanged = DownloadsRepository::setWifiOnlyEnabled,
            notifyOnCompleteEnabled = notifyOnCompleteEnabled,
            notifyOnCompleteError = notifyOnCompleteError,
            onNotifyOnCompleteChanged = DownloadsRepository::setNotifyOnCompleteEnabled,
            onDismiss = { showSettings = false },
        )
    }

    if (showCleanupSheet) {
        DownloadCleanupSheet(
            items = watchedCleanupItems,
            onConfirm = { ids ->
                showCleanupSheet = false
                cleanupPendingIds = ids
            },
            onDismiss = { showCleanupSheet = false },
        )
    }

    val pendingCleanupIds = cleanupPendingIds
    if (pendingCleanupIds != null) {
        NuvioStatusModal(
            title = stringResource(Res.string.downloads_cleanup_confirm_title),
            message = stringResource(
                Res.string.downloads_cleanup_confirm_message,
                pendingCleanupIds.size,
            ),
            isVisible = true,
            destructive = true,
            confirmText = stringResource(Res.string.action_delete),
            dismissText = stringResource(Res.string.action_no),
            onConfirm = {
                DownloadsRepository.removeDownloads(pendingCleanupIds)
                cleanupPendingIds = null
            },
            onDismiss = { cleanupPendingIds = null },
        )
    }

    val pendingDeletionId = downloadPendingDeletionId
    if (pendingDeletionId != null) {
        NuvioStatusModal(
            title = stringResource(Res.string.action_delete_confirm_title),
            message = stringResource(Res.string.action_delete_confirm_message),
            isVisible = true,
            destructive = true,
            confirmText = stringResource(Res.string.action_yes),
            dismissText = stringResource(Res.string.action_no),
            onConfirm = {
                DownloadsRepository.cancelDownload(pendingDeletionId)
                downloadPendingDeletionId = null
            },
            onDismiss = { downloadPendingDeletionId = null },
        )
    }
}

private fun LazyListScope.downloadsRootContent(
    uiState: DownloadsUiState,
    isSearching: Boolean,
    sortOption: DownloadSortOption,
    watchedKeys: Set<String>,
    fullyWatchedSeriesKeys: Set<String>,
    onOpenDownload: (DownloadItem) -> Unit,
    onOpenShow: (showId: String, title: String) -> Unit,
    onDeleteDownload: (String) -> Unit,
) {
    val activeItems = uiState.activeItems
    val completedMovies = sortDownloadMovies(
        uiState.completedItems.filterNot(DownloadItem::isEpisode),
        sortOption,
    )
    val completedShows = sortDownloadShows(
        uiState.completedItems
            .filter(DownloadItem::isEpisode)
            .groupBy { it.parentMetaId }
            .mapNotNull { (_, episodes) ->
                episodes.firstOrNull()?.let { first ->
                    first to episodes
                }
            },
        sortOption,
    )

    if (activeItems.isNotEmpty()) {
        item {
            SectionTitle(stringResource(Res.string.downloads_section_active))
        }
        items(
            items = activeItems,
            key = { it.id },
        ) { item ->
            DownloadRow(
                item = item,
                onOpen = { onOpenDownload(item) },
                onPause = { DownloadsRepository.pauseDownload(item.id) },
                onResume = { DownloadsRepository.resumeDownload(item.id) },
                onRetry = { DownloadsRepository.retryDownload(item.id) },
                onDelete = { onDeleteDownload(item.id) },
                onShare = { shareDownloadedFile(item) },
            )
        }
    }

    if (completedMovies.isNotEmpty()) {
        item {
            SectionTitle(stringResource(Res.string.downloads_section_movies))
        }
        items(
            items = completedMovies,
            key = { it.id },
        ) { item ->
            DownloadRow(
                item = item,
                isWatched = isWatchedDownload(
                    type = item.parentMetaType,
                    id = item.parentMetaId,
                    seasonNumber = item.seasonNumber,
                    episodeNumber = item.episodeNumber,
                    watchedKeys = watchedKeys,
                    fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
                ),
                onToggleWatched = { toggleDownloadedWatched(item) },
                onOpen = { onOpenDownload(item) },
                onPause = { DownloadsRepository.pauseDownload(item.id) },
                onResume = { DownloadsRepository.resumeDownload(item.id) },
                onRetry = { DownloadsRepository.retryDownload(item.id) },
                onDelete = { onDeleteDownload(item.id) },
                onShare = { shareDownloadedFile(item) },
            )
        }
    }

    if (completedShows.isNotEmpty()) {
        item {
            SectionTitle(stringResource(Res.string.downloads_section_shows))
        }
        items(
            items = completedShows,
            key = { (item, _) -> item.parentMetaId },
        ) { (item, episodes) ->
            Surface(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 6.dp)
                    .clickable { onOpenShow(item.parentMetaId, item.title) },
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
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            text = item.title,
                            style = MaterialTheme.typography.titleMedium,
                            color = MaterialTheme.nuvio.colors.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = stringResource(Res.string.downloads_episode_count, episodes.size) +
                                " • " + formatBytes(totalDownloadBytes(episodes)),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.nuvio.colors.textSecondary,
                        )
                    }
                    Icon(
                        imageVector = Icons.Rounded.PlayArrow,
                        contentDescription = null,
                        tint = MaterialTheme.nuvio.colors.textSecondary,
                    )
                }
            }
        }
    }

    if (uiState.items.isEmpty()) {
        item {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 40.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = stringResource(
                        if (isSearching) {
                            Res.string.downloads_search_no_results
                        } else {
                            Res.string.downloads_empty_title
                        },
                    ),
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.nuvio.colors.textSecondary,
                )
            }
        }
    }
}

private fun LazyListScope.downloadsShowContent(
    showId: String,
    episodes: List<DownloadItem>,
    watchedKeys: Set<String>,
    fullyWatchedSeriesKeys: Set<String>,
    onOpenDownload: (DownloadItem) -> Unit,
    onDeleteDownload: (String) -> Unit,
) {
    val showEpisodes = episodes
        .filter { it.parentMetaId == showId }
        .sortedForSeriesDownloads()

    val seasons = showEpisodes
        .groupBy { it.seasonNumber ?: 0 }
        .toList()
        .sortedWith(
            compareBy<Pair<Int, List<DownloadItem>>> { (season, _) ->
                if (season == 0) 0 else 1
            }.thenBy { (season, _) -> if (season == 0) 0 else season },
        )

    if (seasons.isEmpty()) {
        item {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 40.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = stringResource(Res.string.downloads_empty_episodes),
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.nuvio.colors.textSecondary,
                )
            }
        }
        return
    }

    seasons.forEach { (seasonNumber, entries) ->
        item {
            SectionTitle(
                if (seasonNumber == 0) {
                    stringResource(Res.string.episodes_specials)
                } else {
                    stringResource(Res.string.episodes_season, seasonNumber)
                },
            )
        }

        val sortedEpisodes = entries.sortedForSeriesDownloads()

        items(
            items = sortedEpisodes,
            key = { it.id },
        ) { item ->
            DownloadRow(
                item = item,
                isWatched = isWatchedDownload(
                    type = item.parentMetaType,
                    id = item.parentMetaId,
                    seasonNumber = item.seasonNumber,
                    episodeNumber = item.episodeNumber,
                    watchedKeys = watchedKeys,
                    fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
                ),
                onToggleWatched = { toggleDownloadedWatched(item) },
                onOpen = { onOpenDownload(item) },
                onPause = { DownloadsRepository.pauseDownload(item.id) },
                onResume = { DownloadsRepository.resumeDownload(item.id) },
                onRetry = { DownloadsRepository.retryDownload(item.id) },
                onDelete = { onDeleteDownload(item.id) },
                onShare = { shareDownloadedFile(item) },
            )
        }
    }
}

@Composable
private fun DownloadRow(
    item: DownloadItem,
    onOpen: () -> Unit,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onRetry: () -> Unit,
    onDelete: () -> Unit,
    onShare: () -> Unit,
    isWatched: Boolean = false,
    onToggleWatched: (() -> Unit)? = null,
) {
    val displayTitle = item.displayTitle()
    val displaySubtitle = downloadDisplaySubtitle(
        item = item,
        displayTitle = displayTitle,
    )

    Surface(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 6.dp)
            .clickable(enabled = item.isPlayable, onClick = onOpen),
        shape = MaterialTheme.nuvio.shapes.compactCard,
        color = MaterialTheme.nuvio.colors.surfaceCard,
        border = BorderStroke(
            MaterialTheme.nuvio.borders.hairline,
            MaterialTheme.nuvio.colors.borderSubtle,
        ),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.Top,
            ) {
                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Text(
                        text = displayTitle,
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.nuvio.colors.textPrimary,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = displaySubtitle,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.nuvio.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = statusText(item),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.nuvio.colors.textSecondary,
                    )
                }

                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (
                        item.status == DownloadStatus.Completed &&
                        onToggleWatched != null
                    ) {
                        IconButton(onClick = onToggleWatched) {
                            Icon(
                                imageVector = if (isWatched) {
                                    Icons.Default.CheckCircle
                                } else {
                                    Icons.Default.CheckCircleOutline
                                },
                                contentDescription = stringResource(
                                    if (isWatched) {
                                        Res.string.episode_mark_unwatched
                                    } else {
                                        Res.string.episode_mark_watched
                                    },
                                ),
                                tint = if (isWatched) {
                                    MaterialTheme.nuvio.colors.accent
                                } else {
                                    MaterialTheme.nuvio.colors.textSecondary
                                },
                            )
                        }
                    }
                    when (item.status) {
                        DownloadStatus.Downloading -> {
                            IconButton(onClick = onPause) {
                                Icon(
                                    imageVector = Icons.Rounded.Pause,
                                    contentDescription = stringResource(Res.string.compose_action_pause),
                                )
                            }
                        }
                        DownloadStatus.Paused -> {
                            IconButton(onClick = onResume) {
                                Icon(
                                    imageVector = Icons.Rounded.PlayArrow,
                                    contentDescription = stringResource(Res.string.action_resume),
                                )
                            }
                        }
                        DownloadStatus.Failed -> {
                            IconButton(onClick = onRetry) {
                                Icon(
                                    imageVector = Icons.Rounded.Refresh,
                                    contentDescription = stringResource(Res.string.action_retry),
                                )
                            }
                        }
                        DownloadStatus.Completed -> {
                            IconButton(onClick = onOpen) {
                                Icon(
                                    imageVector = Icons.Rounded.PlayArrow,
                                    contentDescription = stringResource(Res.string.action_play),
                                )
                            }
                        }
                    }
                    IconButton(onClick = onShare, enabled = item.isPlayable) {
                        Icon(
                            imageVector = Icons.Rounded.Share,
                            contentDescription = stringResource(Res.string.downloads_share_file),
                        )
                    }
                    IconButton(onClick = onDelete) {
                        Icon(
                            imageVector = Icons.Rounded.Delete,
                            contentDescription = stringResource(Res.string.action_delete),
                        )
                    }
                }
            }

            if (item.status == DownloadStatus.Downloading) {
                if (item.totalBytes != null && item.totalBytes > 0L) {
                    LinearProgressIndicator(
                        progress = { item.progressFraction },
                        modifier = Modifier.fillMaxWidth(),
                        color = MaterialTheme.nuvio.colors.accent,
                        trackColor = MaterialTheme.nuvio.colors.borderDefault,
                    )
                } else {
                    LinearProgressIndicator(
                        modifier = Modifier.fillMaxWidth(),
                        color = MaterialTheme.nuvio.colors.accent,
                        trackColor = MaterialTheme.nuvio.colors.borderDefault,
                    )
                }
            }
        }
    }
}

private fun shareDownloadedFile(item: DownloadItem) {
    if (item.status != DownloadStatus.Completed) return
    val fileUri = DownloadsRepository.playableLocalFileUri(item) ?: return
    PlatformShare.shareFile(fileUri)
}

@Composable
private fun downloadSortOptionLabel(option: DownloadSortOption): String = when (option) {
    DownloadSortOption.NewestFirst -> stringResource(Res.string.downloads_sort_newest)
    DownloadSortOption.OldestFirst -> stringResource(Res.string.downloads_sort_oldest)
    DownloadSortOption.TitleAZ -> stringResource(Res.string.downloads_sort_title_az)
}

@Composable
private fun DownloadsSearchField(
    query: String,
    onQueryChange: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tokens = MaterialTheme.nuvio
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(tokens.colors.surface)
            .padding(start = 12.dp, end = 4.dp, top = 2.dp, bottom = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            imageVector = Icons.Rounded.Search,
            contentDescription = null,
            tint = tokens.colors.textMuted,
            modifier = Modifier.size(20.dp),
        )
        BasicTextField(
            value = query,
            onValueChange = onQueryChange,
            singleLine = true,
            modifier = Modifier
                .weight(1f)
                .padding(horizontal = 8.dp, vertical = 14.dp),
            textStyle = MaterialTheme.typography.bodyMedium.copy(color = tokens.colors.textPrimary),
            cursorBrush = SolidColor(tokens.colors.accent),
            decorationBox = { innerTextField ->
                Box {
                    if (query.isEmpty()) {
                        Text(
                            text = stringResource(Res.string.downloads_search_placeholder),
                            style = MaterialTheme.typography.bodyMedium,
                            color = tokens.colors.textMuted,
                        )
                    }
                    innerTextField()
                }
            },
        )
        if (query.isNotEmpty()) {
            IconButton(onClick = { onQueryChange("") }) {
                Icon(
                    imageVector = Icons.Rounded.Close,
                    contentDescription = stringResource(Res.string.downloads_search_clear),
                    tint = tokens.colors.textMuted,
                    modifier = Modifier.size(20.dp),
                )
            }
        }
    }
}

@Composable
private fun DownloadsBulkControl(
    state: DownloadsBulkControlState,
    onPauseAll: () -> Unit,
    onResumeAll: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.Start,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        when (state.action) {
            DownloadsBulkAction.PauseAll -> TextButton(onClick = onPauseAll) {
                Icon(
                    imageVector = Icons.Rounded.Pause,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp),
                )
                Spacer(modifier = Modifier.size(6.dp))
                Text(
                    text = if (state.pausedCount > 0) {
                        stringResource(
                            Res.string.downloads_bulk_pause_all_with_paused,
                            state.pausedCount,
                        )
                    } else {
                        stringResource(Res.string.downloads_bulk_pause_all)
                    },
                )
            }

            DownloadsBulkAction.ResumeAll -> TextButton(onClick = onResumeAll) {
                Icon(
                    imageVector = Icons.Rounded.PlayArrow,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp),
                )
                Spacer(modifier = Modifier.size(6.dp))
                Text(
                    text = stringResource(
                        Res.string.downloads_bulk_resume_all,
                        state.pausedCount,
                    ),
                )
            }
        }
    }
}

private fun DownloadItem.displayTitle(): String =
    if (isEpisode) {
        episodeTitle?.trim()?.takeIf { it.isNotBlank() } ?: title
    } else {
        title
    }

@Composable
private fun downloadDisplaySubtitle(
    item: DownloadItem,
    displayTitle: String,
): String {
    val seasonNumber = item.seasonNumber
    val episodeNumber = item.episodeNumber
    if (seasonNumber == null || episodeNumber == null) {
        return item.displaySubtitle
    }

    val episodeCode = stringResource(
        Res.string.compose_player_episode_code_full,
        seasonNumber,
        episodeNumber,
    )
    return listOf(
        episodeCode,
        item.episodeTitle?.trim().orEmpty().takeIf { it.isNotBlank() && it != displayTitle },
        item.title.trim().takeIf { it.isNotBlank() && it != displayTitle },
    ).filterNotNull().joinToString(" • ")
}

@Composable
private fun SectionTitle(title: String) {
    Text(
        text = title,
        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
        style = MaterialTheme.typography.labelLarge,
        color = MaterialTheme.nuvio.colors.textSecondary,
        fontWeight = FontWeight.SemiBold,
    )
}

@Composable
private fun statusText(item: DownloadItem): String {
    val size = if (item.totalBytes != null && item.totalBytes > 0L) {
        "${formatBytes(item.downloadedBytes)} / ${formatBytes(item.totalBytes)}"
    } else {
        formatBytes(item.downloadedBytes)
    }

    if (item.isWaitingForWifi) {
        return stringResource(Res.string.downloads_status_waiting_for_wifi, size)
    }

    return when (item.status) {
        DownloadStatus.Downloading -> stringResource(Res.string.downloads_status_downloading, size)
        DownloadStatus.Paused -> stringResource(Res.string.downloads_status_paused, size)
        DownloadStatus.Completed -> stringResource(
            Res.string.downloads_status_completed,
            formatBytes(item.fileSizeBytes),
        )
        DownloadStatus.Failed -> item.errorMessage ?: stringResource(Res.string.downloads_status_failed)
    }
}

internal fun formatBytes(bytes: Long): String {
    if (bytes <= 0L) return "0 ${localizedByteUnit("B")}"
    val kib = 1024.0
    val mib = kib * 1024.0
    val gib = mib * 1024.0
    val value = bytes.toDouble()
    return when {
        value >= gib -> "${((value / gib) * 10.0).toInt() / 10.0} ${localizedByteUnit("GB")}"
        value >= mib -> "${((value / mib) * 10.0).toInt() / 10.0} ${localizedByteUnit("MB")}"
        value >= kib -> "${((value / kib) * 10.0).toInt() / 10.0} ${localizedByteUnit("KB")}"
        else -> "$bytes ${localizedByteUnit("B")}"
    }
}
