package com.nuvio.app.features.downloads

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class DownloadCompletionNotificationTest {
    @Test
    fun notificationOnlyRunsWhenEnabledAndAppIsInBackground() {
        assertTrue(shouldNotifyDownloadCompleted(notifyEnabled = true, appInBackground = true))
        assertFalse(shouldNotifyDownloadCompleted(notifyEnabled = false, appInBackground = true))
        assertFalse(shouldNotifyDownloadCompleted(notifyEnabled = true, appInBackground = false))
        assertFalse(shouldNotifyDownloadCompleted(notifyEnabled = false, appInBackground = false))
    }

    @Test
    fun notificationTitleFallsBackToEpisodeThenFileName() {
        assertEquals("Series", downloadCompletionNotificationTitle(" Series ", "Pilot", "file.mp4"))
        assertEquals("Pilot", downloadCompletionNotificationTitle("", " Pilot ", "file.mp4"))
        assertEquals("file.mp4", downloadCompletionNotificationTitle("", null, "file.mp4"))
    }
}
