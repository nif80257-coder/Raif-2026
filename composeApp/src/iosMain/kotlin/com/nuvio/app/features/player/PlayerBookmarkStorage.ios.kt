package com.nuvio.app.features.player

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object PlayerBookmarkStorage {
    private const val payloadKey = "player_bookmarks_payload"

    actual fun loadPayload(profileId: Int): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(payloadKey, profileId))

    actual fun savePayload(profileId: Int, payload: String) {
        val defaults = NSUserDefaults.standardUserDefaults
        val key = ProfileScopedKey.of(payloadKey, profileId)
        if (payload.isBlank()) {
            defaults.removeObjectForKey(key)
        } else {
            defaults.setObject(payload, forKey = key)
        }
    }
}
