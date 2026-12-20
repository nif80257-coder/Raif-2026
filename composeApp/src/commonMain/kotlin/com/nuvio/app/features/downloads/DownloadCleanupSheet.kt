package com.nuvio.app.features.downloads

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.nuvio.app.core.ui.NuvioModalBottomSheet
import com.nuvio.app.core.ui.NuvioPrimaryButton
import com.nuvio.app.core.ui.dismissNuvioBottomSheet
import com.nuvio.app.core.ui.nuvio
import kotlinx.coroutines.launch
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.compose_player_episode_code_full
import nuvio.composeapp.generated.resources.downloads_cleanup_action
import nuvio.composeapp.generated.resources.downloads_cleanup_description
import nuvio.composeapp.generated.resources.downloads_cleanup_empty
import nuvio.composeapp.generated.resources.downloads_cleanup_remove_count
import nuvio.composeapp.generated.resources.downloads_cleanup_title
import org.jetbrains.compose.resources.stringResource

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DownloadCleanupSheet(
    items: List<DownloadItem>,
    onConfirm: (List<String>) -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberBottomSheetState(initialValue = SheetValue.Hidden)
    val scope = rememberCoroutineScope()
    val dismiss: () -> Unit = {
        scope.launch { dismissNuvioBottomSheet(sheetState, onDismiss) }
    }
    var selectedIds by remember(items) { mutableStateOf(items.map { it.id }.toSet()) }
    val toggle: (String) -> Unit = { id ->
        selectedIds = if (id in selectedIds) selectedIds - id else selectedIds + id
    }

    NuvioModalBottomSheet(
        onDismissRequest = dismiss,
        sheetState = sheetState,
    ) {
        Text(
            text = stringResource(Res.string.downloads_cleanup_title),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
        )
        Text(
            text = stringResource(Res.string.downloads_cleanup_description),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.nuvio.colors.textSecondary,
            modifier = Modifier.padding(horizontal = 20.dp),
        )
        if (items.isEmpty()) {
            Text(
                text = stringResource(Res.string.downloads_cleanup_empty),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.nuvio.colors.textSecondary,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 24.dp),
            )
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 340.dp),
            ) {
                items(items = items, key = { it.id }) { item ->
                    val selected = item.id in selectedIds
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { toggle(item.id) }
                            .padding(horizontal = 16.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Checkbox(
                            checked = selected,
                            onCheckedChange = { toggle(item.id) },
                        )
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = item.cleanupTitle(),
                                style = MaterialTheme.typography.titleSmall,
                                color = MaterialTheme.nuvio.colors.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = item.cleanupSubtitle(),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.nuvio.colors.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(4.dp))
        NuvioPrimaryButton(
            text = if (selectedIds.isEmpty()) {
                stringResource(Res.string.downloads_cleanup_action)
            } else {
                stringResource(Res.string.downloads_cleanup_remove_count, selectedIds.size)
            },
            enabled = selectedIds.isNotEmpty(),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 16.dp),
            onClick = { onConfirm(selectedIds.toList()) },
        )
    }
}

private fun DownloadItem.cleanupTitle(): String =
    if (isEpisode) {
        episodeTitle?.trim()?.takeIf { it.isNotBlank() } ?: title
    } else {
        title
    }

@Composable
private fun DownloadItem.cleanupSubtitle(): String {
    val episodeCode = if (seasonNumber != null && episodeNumber != null) {
        stringResource(
            Res.string.compose_player_episode_code_full,
            seasonNumber,
            episodeNumber,
        )
    } else {
        null
    }
    return listOfNotNull(
        episodeCode,
        title,
        formatBytes(totalBytes ?: downloadedBytes),
    ).joinToString(" • ")
}
