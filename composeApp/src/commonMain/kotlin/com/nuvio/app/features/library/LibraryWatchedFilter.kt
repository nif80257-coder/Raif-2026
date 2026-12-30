package com.nuvio.app.features.library

import com.nuvio.app.features.watching.application.WatchingState

internal data class LibraryHiddenWatchedResult(
    val sections: List<LibrarySection>,
    val hiddenCount: Int,
)

/**
 * Drops watched movies and series whose episodes are all watched from the Saved library view.
 *
 * Items stay saved; only the displayed sections change, so turning the switch off brings every
 * title back. Watched status matches the poster badge the library already draws.
 */
internal fun hideWatchedLibrarySections(
    sections: List<LibrarySection>,
    watchedKeys: Set<String>,
    fullyWatchedSeriesKeys: Set<String>,
    hideWatched: Boolean,
): LibraryHiddenWatchedResult {
    if (!hideWatched) return LibraryHiddenWatchedResult(sections = sections, hiddenCount = 0)
    val hiddenKeys = linkedSetOf<String>()
    val visibleSections = sections.mapNotNull { section ->
        val visibleItems = section.items.filterNot { item ->
            val isWatched = WatchingState.isPosterWatched(
                watchedKeys = watchedKeys,
                item = item.toMetaPreview(),
                fullyWatchedSeriesKeys = fullyWatchedSeriesKeys,
            )
            if (isWatched) hiddenKeys += libraryDisplayItemKey(item)
            isWatched
        }
        if (visibleItems.isEmpty()) null else section.copy(items = visibleItems)
    }
    return LibraryHiddenWatchedResult(
        sections = visibleSections,
        hiddenCount = hiddenKeys.size,
    )
}
