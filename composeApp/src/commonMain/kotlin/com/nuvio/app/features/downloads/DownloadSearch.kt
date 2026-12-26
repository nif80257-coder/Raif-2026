package com.nuvio.app.features.downloads

import com.nuvio.app.features.search.normalizeSearchText

/**
 * The downloads that match what the viewer typed, by title, episode title or episode number.
 *
 * Every word of the query has to appear in the row's text, so typing part of a title narrows the
 * list as it is typed. An episode also carries its season and episode number in the forms a viewer
 * writes them (S01E02, 1x02, E02, and the numbers on their own), and Arabic and Latin letters are
 * compared after the same folding the search screen applies. A blank query leaves the list as it is.
 */
internal fun filterDownloadedItems(
    items: List<DownloadItem>,
    query: String,
): List<DownloadItem> {
    val words = normalizeSearchText(query).split(' ').filter { it.isNotBlank() }
    if (words.isEmpty()) return items
    return items.filter { item ->
        val searchable = normalizeSearchText(item.downloadSearchText())
        words.all { word -> searchable.contains(word) }
    }
}

private fun DownloadItem.downloadSearchText(): String = buildString {
    append(title)
    append(' ')
    append(streamTitle)
    val episodeTitleText = episodeTitle.orEmpty()
    if (episodeTitleText.isNotBlank()) {
        append(' ')
        append(episodeTitleText)
    }
    if (isEpisode) {
        val season = seasonNumber
        val episode = episodeNumber
        if (season != null && episode != null) {
            val paddedSeason = season.toString().padStart(2, '0')
            val paddedEpisode = episode.toString().padStart(2, '0')
            append(' ')
            append("S${paddedSeason}E${paddedEpisode}")
            append(' ')
            append("S${season}E${episode}")
            append(' ')
            append("${season}x${paddedEpisode}")
            append(' ')
            append("${season}x$episode")
            append(' ')
            append("E${paddedEpisode}")
            append(' ')
            append("E$episode")
            append(' ')
            append("season $season episode $episode")
            append(' ')
            append(episode)
        }
    }
}
