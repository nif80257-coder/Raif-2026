package com.nuvio.app.features.player

import com.nuvio.app.features.streams.StreamItem
import com.nuvio.app.features.streams.releaseIdentityKey

/**
 * The source the player tries after the viewer marked [broken] as not working.
 *
 * [streams] is the list the sources sheet draws, in its own order. The rows below the reported one
 * are tried first, then the rows above it, so a source in the middle of the list still leaves the
 * later ones as the next thing to try. A row is skipped when it is the reported source, when its
 * release is one of [failedReleaseKeys] (the release just reported is already there, so its other
 * copies rest with it) or when [selectable] says it cannot start playback at all.
 */
internal fun nextSourceAfterBrokenStream(
    streams: List<StreamItem>,
    broken: StreamItem,
    failedReleaseKeys: Set<String>,
    selectable: (StreamItem) -> Boolean,
): StreamItem? {
    if (streams.isEmpty()) return null
    val brokenIndex = streams.indexOfFirst { it === broken }.takeIf { it >= 0 }
        ?: streams.indexOfFirst { it == broken }
    val ordered = if (brokenIndex >= 0) {
        streams.drop(brokenIndex + 1) + streams.take(brokenIndex)
    } else {
        streams
    }
    return ordered.firstOrNull { candidate ->
        candidate != broken &&
            candidate.releaseIdentityKey()?.let(failedReleaseKeys::contains) != true &&
            selectable(candidate)
    }
}
