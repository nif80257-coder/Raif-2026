package com.nuvio.app.features.notifications

internal expect object UpcomingEpisodesGroupingStorage {
    fun loadGrouping(): String?
    fun saveGrouping(grouping: String?)
}
