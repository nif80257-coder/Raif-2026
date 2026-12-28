package com.nuvio.app.features.player

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object PlaybackSpeedMemoryStorage {
    private const val SpeedKey = "playback_speed"

    actual fun load(profileId: Int, titleKey: String): Float? {
        val id = titleKey.trim().takeIf { it.isNotBlank() } ?: return null
        val defaults = NSUserDefaults.standardUserDefaults
        val key = storageKey(profileId, id)
        if (defaults.objectForKey(key) == null) return null
        return playbackSpeedToRemember(defaults.doubleForKey(key).toFloat())
    }

    actual fun save(profileId: Int, titleKey: String, speed: Float?) {
        val id = titleKey.trim().takeIf { it.isNotBlank() } ?: return
        val defaults = NSUserDefaults.standardUserDefaults
        val key = storageKey(profileId, id)
        val remembered = speed?.let(::playbackSpeedToRemember)
        if (remembered == null) {
            defaults.removeObjectForKey(key)
        } else {
            defaults.setDouble(remembered.toDouble(), forKey = key)
        }
    }

    private fun storageKey(profileId: Int, titleKey: String): String =
        ProfileScopedKey.of("$SpeedKey|$titleKey", profileId)
}
