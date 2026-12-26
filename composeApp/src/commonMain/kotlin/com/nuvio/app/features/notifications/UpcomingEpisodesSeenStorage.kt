package com.nuvio.app.features.notifications

internal expect object UpcomingEpisodesSeenStorage {
    fun loadSeenReleaseDate(): String?
    fun saveSeenReleaseDate(releaseDateIso: String?)
}
