package com.nuvio.app.features.notifications

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object UpcomingEpisodesGroupingStorage {
    private const val groupingKey = "upcoming_episodes_grouping"

    actual fun loadGrouping(): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(groupingKey))

    actual fun saveGrouping(grouping: String?) {
        val key = ProfileScopedKey.of(groupingKey)
        if (grouping.isNullOrBlank()) {
            NSUserDefaults.standardUserDefaults.removeObjectForKey(key)
        } else {
            NSUserDefaults.standardUserDefaults.setObject(grouping, forKey = key)
        }
    }
}
