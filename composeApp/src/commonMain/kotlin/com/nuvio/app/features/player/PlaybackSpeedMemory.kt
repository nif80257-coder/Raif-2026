package com.nuvio.app.features.player

import kotlin.math.abs

internal const val PLAYBACK_SPEED_DEFAULT = 1f
internal const val PLAYBACK_SPEED_MIN = 0.25f
internal const val PLAYBACK_SPEED_MAX = 4f

internal val PLAYBACK_SPEED_MENU_OPTIONS: List<Float> = listOf(
    0.5f,
    0.75f,
    1f,
    1.25f,
    1.5f,
    1.75f,
    2f,
)

/** The title identity used to remember playback speed; a series uses its parent id. */
internal fun playbackSpeedMemoryKey(parentMetaId: String, title: String): String? =
    parentMetaId.trim().takeIf { it.isNotBlank() }
        ?: title.trim().takeIf { it.isNotBlank() }

internal fun normalizePlaybackSpeed(speed: Float): Float =
    if (speed.isFinite() && speed > 0f) {
        speed.coerceIn(PLAYBACK_SPEED_MIN, PLAYBACK_SPEED_MAX)
    } else {
        PLAYBACK_SPEED_DEFAULT
    }

internal fun isDefaultPlaybackSpeed(speed: Float): Boolean =
    abs(normalizePlaybackSpeed(speed) - PLAYBACK_SPEED_DEFAULT) < 0.01f

/** What to store for [speed]: null returns the title to the default speed and forgets it. */
internal fun playbackSpeedToRemember(speed: Float): Float? =
    normalizePlaybackSpeed(speed).takeUnless(::isDefaultPlaybackSpeed)

internal fun rememberedPlaybackSpeed(stored: Float?): Float =
    stored?.let(::normalizePlaybackSpeed) ?: PLAYBACK_SPEED_DEFAULT

internal expect object PlaybackSpeedMemoryStorage {
    fun load(profileId: Int, titleKey: String): Float?
    fun save(profileId: Int, titleKey: String, speed: Float?)
}
