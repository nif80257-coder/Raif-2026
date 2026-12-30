package com.nuvio.app.features.player

import com.nuvio.app.core.ui.NuvioToastController
import kotlinx.coroutines.launch
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.player_bookmarks_added_at
import org.jetbrains.compose.resources.getString

/**
 * Opens the bookmarks panel for the playing item and closes the side panels that would cover it.
 */
internal fun PlayerScreenRuntime.openBookmarksPanel() {
    showBookmarksPanel = true
    showSourcesPanel = false
    showEpisodesPanel = false
    showChaptersPanel = false
    controlsVisible = false
}

internal fun PlayerScreenRuntime.dismissBookmarksPanel() {
    showBookmarksPanel = false
    controlsVisible = true
}

internal fun PlayerScreenRuntime.requestAddBookmark(positionMs: Long) {
    bookmarkDialogPositionMs = positionMs.coerceAtLeast(0L)
}

internal fun PlayerScreenRuntime.dismissAddBookmarkDialog() {
    bookmarkDialogPositionMs = null
}

internal fun PlayerScreenRuntime.saveBookmarkAtPendingPosition(label: String?) {
    val positionMs = bookmarkDialogPositionMs ?: return
    bookmarkDialogPositionMs = null
    val bookmark = PlayerBookmarkRepository.add(
        profileId = profileId,
        contentId = parentMetaId,
        positionMs = positionMs,
        seasonNumber = activeSeasonNumber,
        episodeNumber = activeEpisodeNumber,
        label = label,
    ) ?: return
    scope.launch {
        val message = getString(
            Res.string.player_bookmarks_added_at,
            formatPlaybackTime(bookmark.positionMs),
        )
        NuvioToastController.show(message)
    }
}

internal fun PlayerScreenRuntime.deleteBookmark(bookmarkId: String) {
    PlayerBookmarkRepository.remove(profileId, bookmarkId)
}

internal fun PlayerScreenRuntime.seekToBookmark(bookmark: PlayerBookmark) {
    showBookmarksPanel = false
    val durationMs = playbackSnapshot.durationMs
    val targetMs = if (durationMs > 0L) {
        bookmark.positionMs.coerceIn(0L, durationMs - 1L)
    } else {
        bookmark.positionMs.coerceAtLeast(0L)
    }
    playerController?.seekTo(targetMs)
    scheduleProgressSyncAfterSeek()
    controlsVisible = true
}
