package com.nuvio.app.features.player

/** The series (or movie) identity that remembers a subtitle delay across its episodes. */
internal fun subtitleDelayMemoryKey(parentMetaId: String, title: String): String? =
    parentMetaId.trim().takeIf { it.isNotBlank() }
        ?: title.trim().takeIf { it.isNotBlank() }

/** An episode's own delay overrides the delay stored for its series or movie. */
internal fun resolveSubtitleDelayMs(episodeDelayMs: Int?, titleDelayMs: Int?): Int =
    (episodeDelayMs ?: titleDelayMs ?: 0).coerceIn(SUBTITLE_DELAY_MIN_MS, SUBTITLE_DELAY_MAX_MS)
