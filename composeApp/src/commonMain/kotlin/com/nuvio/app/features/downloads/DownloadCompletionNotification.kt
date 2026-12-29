package com.nuvio.app.features.downloads

/** Whether a completed download should raise a local notification right now. */
internal fun shouldNotifyDownloadCompleted(
    notifyEnabled: Boolean,
    appInBackground: Boolean,
): Boolean = notifyEnabled && appInBackground

/** The notification title: the title of the movie or series, with episode and file name fallbacks. */
internal fun downloadCompletionNotificationTitle(
    title: String,
    episodeTitle: String?,
    fileName: String,
): String = title.trim()
    .ifBlank { episodeTitle?.trim().orEmpty() }
    .ifBlank { fileName.trim() }
