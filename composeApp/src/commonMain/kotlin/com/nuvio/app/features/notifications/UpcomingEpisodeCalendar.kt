package com.nuvio.app.features.notifications

internal enum class CalendarEventAddResult {
    Added,
    PermissionDenied,
    Failed,
}

internal expect object UpcomingEpisodeCalendarPlatform {
    suspend fun addEpisodeToCalendar(title: String, releaseDateIso: String): CalendarEventAddResult
}

/**
 * The event name an upcoming episode gets in the device calendar: the series, its season and
 * episode, and the episode title when there is one.
 */
internal fun upcomingEpisodeCalendarEventTitle(episode: UpcomingEpisode): String {
    val seasonNumber = episode.seasonNumber
    val episodeNumber = episode.episodeNumber
    val episodeCode = if (seasonNumber != null && episodeNumber != null) {
        "S${seasonNumber.toString().padStart(2, '0')}E${episodeNumber.toString().padStart(2, '0')}"
    } else {
        null
    }
    return listOfNotNull(
        episode.series.name.trim().takeIf { it.isNotBlank() },
        episodeCode,
        episode.episodeTitle?.trim()?.takeIf { it.isNotBlank() },
    ).joinToString(" • ")
}

/** Adds the episode's release date to the device calendar as an all-day event. */
internal suspend fun addUpcomingEpisodeToCalendar(episode: UpcomingEpisode): CalendarEventAddResult =
    UpcomingEpisodeCalendarPlatform.addEpisodeToCalendar(
        title = upcomingEpisodeCalendarEventTitle(episode),
        releaseDateIso = episode.releaseDateIso,
    )
