package com.nuvio.app.features.downloads

/** How completed downloads are ordered in the Downloads list; the choice is remembered per profile. */
internal enum class DownloadSortOption {
    NewestFirst,
    OldestFirst,
    TitleAZ,
}

/** Sorts completed movie rows by the chosen order; the active section keeps its own order. */
internal fun sortDownloadMovies(
    items: List<DownloadItem>,
    option: DownloadSortOption,
): List<DownloadItem> = when (option) {
    DownloadSortOption.NewestFirst -> items.sortedWith(
        compareByDescending<DownloadItem> { it.createdAtEpochMs }
            .thenBy { it.title.trim().lowercase() }
            .thenBy { it.id },
    )

    DownloadSortOption.OldestFirst -> items.sortedWith(
        compareBy<DownloadItem> { it.createdAtEpochMs }
            .thenBy { it.title.trim().lowercase() }
            .thenBy { it.id },
    )

    DownloadSortOption.TitleAZ -> items.sortedWith(
        compareBy<DownloadItem> { it.title.trim().lowercase() }
            .thenByDescending { it.createdAtEpochMs }
            .thenBy { it.id },
    )
}

/**
 * Sorts the show rows by the chosen order. A show row stands for all its downloaded episodes:
 * newest first puts the show whose episode was downloaded most recently on top, oldest first the
 * show that was downloaded earliest, and title A–Z orders by the show's name. Episodes inside a
 * show row are not touched — the show screen keeps them in season and episode order.
 */
internal fun sortDownloadShows(
    shows: List<Pair<DownloadItem, List<DownloadItem>>>,
    option: DownloadSortOption,
): List<Pair<DownloadItem, List<DownloadItem>>> = when (option) {
    DownloadSortOption.NewestFirst -> shows.sortedWith(
        compareByDescending<Pair<DownloadItem, List<DownloadItem>>> { (_, episodes) ->
            episodes.maxOfOrNull { it.createdAtEpochMs } ?: 0L
        }
            .thenBy { (item, _) -> item.title.trim().lowercase() }
            .thenBy { (item, _) -> item.parentMetaId },
    )

    DownloadSortOption.OldestFirst -> shows.sortedWith(
        compareBy<Pair<DownloadItem, List<DownloadItem>>> { (_, episodes) ->
            episodes.minOfOrNull { it.createdAtEpochMs } ?: Long.MAX_VALUE
        }
            .thenBy { (item, _) -> item.title.trim().lowercase() }
            .thenBy { (item, _) -> item.parentMetaId },
    )

    DownloadSortOption.TitleAZ -> shows.sortedWith(
        compareBy<Pair<DownloadItem, List<DownloadItem>>> { (item, _) -> item.title.trim().lowercase() }
            .thenBy { (item, _) -> item.parentMetaId },
    )
}
