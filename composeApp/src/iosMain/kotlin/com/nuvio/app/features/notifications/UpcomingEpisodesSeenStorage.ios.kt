package com.nuvio.app.features.notifications

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object UpcomingEpisodesSeenStorage {
    private const val seenReleaseDateKey = "upcoming_episodes_seen_release_date"

    actual fun loadSeenReleaseDate(): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(seenReleaseDateKey))
            ?.trim()
            ?.takeIf { it.isNotBlank() }

    actual fun saveSeenReleaseDate(releaseDateIso: String?) {
        val key = ProfileScopedKey.of(seenReleaseDateKey)
        if (releaseDateIso.isNullOrBlank()) {
            NSUserDefaults.standardUserDefaults.removeObjectForKey(key)
        } else {
            NSUserDefaults.standardUserDefaults.setObject(releaseDateIso, forKey = key)
        }
    }
}
