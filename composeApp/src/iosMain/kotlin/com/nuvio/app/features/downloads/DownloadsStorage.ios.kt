package com.nuvio.app.features.downloads

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object DownloadsStorage {
    private const val payloadKey = "downloads_payload"
    private const val wifiOnlyKey = "downloads_wifi_only"

    actual fun loadPayload(): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(payloadKey))

    actual fun savePayload(payload: String) {
        NSUserDefaults.standardUserDefaults.setObject(payload, forKey = ProfileScopedKey.of(payloadKey))
    }

    actual fun loadWifiOnlyEnabled(): Boolean? =
        when (NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(wifiOnlyKey))) {
            "1" -> true
            "0" -> false
            else -> null
        }

    actual fun saveWifiOnlyEnabled(enabled: Boolean) {
        NSUserDefaults.standardUserDefaults.setObject(
            if (enabled) "1" else "0",
            forKey = ProfileScopedKey.of(wifiOnlyKey),
        )
    }
}
