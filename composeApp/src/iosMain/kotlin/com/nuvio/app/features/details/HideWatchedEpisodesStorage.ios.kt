package com.nuvio.app.features.details

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object HideWatchedEpisodesStorage {
    private const val HideWatchedKey = "hide_watched_episodes"

    actual fun load(profileId: Int, seriesId: String): Boolean {
        val id = seriesId.trim().takeIf { it.isNotBlank() } ?: return false
        val defaults = NSUserDefaults.standardUserDefaults
        val key = storageKey(profileId, id)
        if (defaults.objectForKey(key) == null) return false
        return defaults.boolForKey(key)
    }

    actual fun save(profileId: Int, seriesId: String, enabled: Boolean) {
        val id = seriesId.trim().takeIf { it.isNotBlank() } ?: return
        val defaults = NSUserDefaults.standardUserDefaults
        val key = storageKey(profileId, id)
        if (enabled) {
            defaults.setBool(true, forKey = key)
        } else {
            defaults.removeObjectForKey(key)
        }
    }

    private fun storageKey(profileId: Int, seriesId: String): String =
        ProfileScopedKey.of("$HideWatchedKey|$seriesId", profileId)
}
