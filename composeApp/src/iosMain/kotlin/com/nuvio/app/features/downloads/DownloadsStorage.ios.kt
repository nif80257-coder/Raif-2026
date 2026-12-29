package com.nuvio.app.features.downloads

import com.nuvio.app.core.storage.ProfileScopedKey
import platform.Foundation.NSUserDefaults

internal actual object DownloadsStorage {
    private const val payloadKey = "downloads_payload"
    private const val wifiOnlyKey = "downloads_wifi_only"
    private const val notifyOnCompleteKey = "downloads_notify_on_complete"
    private const val sortOrderKey = "downloads_sort_order"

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

    actual fun loadNotifyOnCompleteEnabled(): Boolean? =
        when (NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(notifyOnCompleteKey))) {
            "1" -> true
            "0" -> false
            else -> null
        }

    actual fun saveNotifyOnCompleteEnabled(enabled: Boolean) {
        NSUserDefaults.standardUserDefaults.setObject(
            if (enabled) "1" else "0",
            forKey = ProfileScopedKey.of(notifyOnCompleteKey),
        )
    }

    actual fun loadSortOrder(): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(ProfileScopedKey.of(sortOrderKey))

    actual fun saveSortOrder(value: String) {
        NSUserDefaults.standardUserDefaults.setObject(value, forKey = ProfileScopedKey.of(sortOrderKey))
    }
}
