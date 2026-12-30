package com.nuvio.app.features.player

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bookmarks
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.nuvio.app.core.ui.DialogButton
import com.nuvio.app.core.ui.DialogButtonStyle
import com.nuvio.app.core.ui.DialogButtons
import com.nuvio.app.core.ui.DialogSurface
import com.nuvio.app.core.ui.NuvioStatusModal
import com.nuvio.app.core.ui.nuvio
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.action_cancel
import nuvio.composeapp.generated.resources.action_close
import nuvio.composeapp.generated.resources.action_delete
import nuvio.composeapp.generated.resources.action_save
import nuvio.composeapp.generated.resources.compose_player_episode_code_episode_only
import nuvio.composeapp.generated.resources.compose_player_episode_code_full
import nuvio.composeapp.generated.resources.player_bookmarks_add_action
import nuvio.composeapp.generated.resources.player_bookmarks_delete
import nuvio.composeapp.generated.resources.player_bookmarks_delete_confirm_message
import nuvio.composeapp.generated.resources.player_bookmarks_delete_confirm_title
import nuvio.composeapp.generated.resources.player_bookmarks_dialog_title
import nuvio.composeapp.generated.resources.player_bookmarks_empty
import nuvio.composeapp.generated.resources.player_bookmarks_empty_hint
import nuvio.composeapp.generated.resources.player_bookmarks_label_placeholder
import nuvio.composeapp.generated.resources.player_bookmarks_panel_title
import org.jetbrains.compose.resources.stringResource

/**
 * This title's bookmarks for the moment being watched, earliest first. Tapping one seeks to it at
 * once, and deleting one asks for confirmation first.
 */
@Composable
internal fun PlayerBookmarksPanel(
    visible: Boolean,
    bookmarks: List<PlayerBookmark>,
    onAddBookmark: () -> Unit,
    onBookmarkSelected: (PlayerBookmark) -> Unit,
    onBookmarkDeleted: (String) -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    var pendingDelete by remember { mutableStateOf<PlayerBookmark?>(null) }

    PlayerSidePanel(
        visible = visible,
        onDismiss = onDismiss,
        width = 420.dp,
        modifier = modifier,
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(24.dp),
        ) {
            PlayerPanelHeader(
                title = stringResource(Res.string.player_bookmarks_panel_title, bookmarks.size),
            ) {
                PlayerDialogButton(
                    label = stringResource(Res.string.player_bookmarks_add_action),
                    onClick = onAddBookmark,
                )
                PlayerDialogButton(
                    label = stringResource(Res.string.action_close),
                    onClick = onDismiss,
                )
            }

            Spacer(Modifier.height(16.dp))

            if (bookmarks.isEmpty()) {
                EmptyBookmarks()
            } else {
                LazyColumn(
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.fillMaxHeight(),
                ) {
                    items(bookmarks, key = { bookmark -> bookmark.id }) { bookmark ->
                        BookmarkRow(
                            bookmark = bookmark,
                            onSelected = { onBookmarkSelected(bookmark) },
                            onDeleted = { pendingDelete = bookmark },
                        )
                    }
                }
            }
        }
    }

    val deleting = pendingDelete?.takeIf { visible }
    if (deleting != null) {
        NuvioStatusModal(
            title = stringResource(Res.string.player_bookmarks_delete_confirm_title),
            message = stringResource(Res.string.player_bookmarks_delete_confirm_message),
            isVisible = true,
            destructive = true,
            confirmText = stringResource(Res.string.action_delete),
            dismissText = stringResource(Res.string.action_cancel),
            onConfirm = {
                pendingDelete = null
                onBookmarkDeleted(deleting.id)
            },
            onDismiss = { pendingDelete = null },
        )
    }
}

@Composable
internal fun PlayerAddBookmarkDialog(
    positionMs: Long,
    onSave: (String?) -> Unit,
    onDismiss: () -> Unit,
) {
    var label by remember(positionMs) { mutableStateOf("") }

    DialogSurface(
        onDismissRequest = onDismiss,
        title = stringResource(Res.string.player_bookmarks_dialog_title, formatPlaybackTime(positionMs)),
    ) {
        OutlinedTextField(
            value = label,
            onValueChange = { value ->
                if (value.length <= PlayerBookmarkMaxLabelLength) label = value
            },
            modifier = Modifier.fillMaxWidth(),
            singleLine = true,
            placeholder = { Text(stringResource(Res.string.player_bookmarks_label_placeholder)) },
        )
        DialogButtons {
            DialogButton(
                text = stringResource(Res.string.action_cancel),
                onClick = onDismiss,
            )
            DialogButton(
                text = stringResource(Res.string.action_save),
                onClick = { onSave(label) },
                style = DialogButtonStyle.Primary,
            )
        }
    }
}

@Composable
private fun BookmarkRow(
    bookmark: PlayerBookmark,
    onSelected: () -> Unit,
    onDeleted: () -> Unit,
) {
    val tokens = MaterialTheme.nuvio
    val accent = MaterialTheme.colorScheme.primary
    val shape = RoundedCornerShape(12.dp)
    val label = bookmark.label?.trim()?.takeIf { it.isNotBlank() }
    val episodeCode = when {
        bookmark.seasonNumber != null && bookmark.episodeNumber != null ->
            stringResource(Res.string.compose_player_episode_code_full, bookmark.seasonNumber, bookmark.episodeNumber)
        bookmark.episodeNumber != null ->
            stringResource(Res.string.compose_player_episode_code_episode_only, bookmark.episodeNumber)
        else -> null
    }
    val secondary = listOfNotNull(
        if (label != null) formatPlaybackTime(bookmark.positionMs) else null,
        episodeCode,
    ).joinToString(" • ")

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(tokens.colors.surfaceCard)
            .border(1.dp, tokens.colors.borderSubtle, shape)
            .clickable(onClick = onSelected)
            .padding(start = 14.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(
            imageVector = Icons.Rounded.Bookmarks,
            contentDescription = null,
            tint = accent,
            modifier = Modifier.size(20.dp),
        )
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = label ?: formatPlaybackTime(bookmark.positionMs),
                style = MaterialTheme.typography.titleMedium,
                color = tokens.colors.textPrimary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (secondary.isNotBlank()) {
                Text(
                    text = secondary,
                    style = MaterialTheme.typography.bodySmall,
                    color = tokens.colors.textMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        IconButton(onClick = onDeleted) {
            Icon(
                imageVector = Icons.Rounded.Delete,
                contentDescription = stringResource(Res.string.player_bookmarks_delete),
                tint = tokens.colors.textMuted,
                modifier = Modifier.size(20.dp),
            )
        }
    }
}

@Composable
private fun EmptyBookmarks() {
    val tokens = MaterialTheme.nuvio
    Box(
        modifier = Modifier.fillMaxWidth(),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Icon(
                imageVector = Icons.Rounded.Bookmarks,
                contentDescription = null,
                tint = tokens.colors.accent,
                modifier = Modifier.size(36.dp),
            )
            Text(
                text = stringResource(Res.string.player_bookmarks_empty),
                style = MaterialTheme.typography.titleMedium,
                color = tokens.colors.textPrimary,
            )
            Text(
                text = stringResource(Res.string.player_bookmarks_empty_hint),
                style = MaterialTheme.typography.bodyMedium,
                color = tokens.colors.textMuted,
                textAlign = TextAlign.Center,
            )
        }
    }
}
