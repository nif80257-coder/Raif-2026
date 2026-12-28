package com.nuvio.app.features.details

internal expect object HideWatchedEpisodesStorage {
    fun load(profileId: Int, seriesId: String): Boolean
    fun save(profileId: Int, seriesId: String, enabled: Boolean)
}
