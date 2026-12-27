package com.nuvio.app.features.notifications

import com.nuvio.app.features.library.LibraryItem

/** How the Upcoming screen arranges its episodes. */
internal enum class UpcomingEpisodeGrouping(val storedValue: String) {
    /** One section per release day, the nearest day first (the original list). */
    DATE("date"),

    /** One section per followed series, the series whose next episode airs soonest first. */
    SHOW("show"),
}

internal fun upcomingEpisodeGroupingFromStored(value: String?): UpcomingEpisodeGrouping =
    UpcomingEpisodeGrouping.entries.firstOrNull { grouping -> grouping.storedValue == value }
        ?: UpcomingEpisodeGrouping.DATE

/** One followed series on the Upcoming screen, with its next episodes, soonest first. */
internal data class UpcomingShowEpisodes(
    val series: LibraryItem,
    val episodes: List<UpcomingEpisode>,
)

/**
 * The episodes grouped once per followed series, ordered by the series whose next episode airs
 * soonest and then by name; the episodes under a series stay in date order.
 */
internal fun groupUpcomingEpisodesByShow(items: List<UpcomingEpisode>): List<UpcomingShowEpisodes> =
    sortedUpcomingEpisodes(items)
        .groupBy { episode -> "${episode.series.type}:${episode.series.id}" }
        .values
        .map { episodes -> UpcomingShowEpisodes(series = episodes.first().series, episodes = episodes) }
        .sortedWith(
            compareBy<UpcomingShowEpisodes> { group -> group.episodes.first().releaseDateIso }
                .thenBy { group -> group.series.name.lowercase() },
        )
