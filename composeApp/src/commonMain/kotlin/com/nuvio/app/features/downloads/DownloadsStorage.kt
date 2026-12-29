package com.nuvio.app.features.downloads

internal expect object DownloadsStorage {
    fun loadPayload(): String?
    fun savePayload(payload: String)
    fun loadWifiOnlyEnabled(): Boolean?
    fun saveWifiOnlyEnabled(enabled: Boolean)
    fun loadNotifyOnCompleteEnabled(): Boolean?
    fun saveNotifyOnCompleteEnabled(enabled: Boolean)
    fun loadSortOrder(): String?
    fun saveSortOrder(value: String)
}
