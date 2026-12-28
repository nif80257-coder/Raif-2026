package com.nuvio.app.features.player

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PlayerSleepTimerTest {

    @Test
    fun formatsRemainingTime() {
        assertEquals("15:00", formatSleepTimerRemaining(15L * 60_000L))
        assertEquals("1:00", formatSleepTimerRemaining(60_000L))
        assertEquals("0:01", formatSleepTimerRemaining(1L))
        assertEquals("0:00", formatSleepTimerRemaining(0L))
        assertEquals("1:02:05", formatSleepTimerRemaining(3_725_000L))
    }

    @Test
    fun episodeEndOnlyAppliesToTheEpisodeOption() {
        val ended = PlayerPlaybackSnapshot(isEnded = true, durationMs = 100_000L, positionMs = 100_000L)

        assertTrue(shouldSleepAtEpisodeEnd(PlayerSleepTimerOption.END_OF_EPISODE, ended))
        assertFalse(shouldSleepAtEpisodeEnd(PlayerSleepTimerOption.MINUTES_30, ended))
        assertFalse(shouldSleepAtEpisodeEnd(null, ended))
    }

    @Test
    fun episodeEndFiresNearTheEndAndNotBefore() {
        val episode = PlayerSleepTimerOption.END_OF_EPISODE
        val nearEnd = PlayerPlaybackSnapshot(
            isPlaying = true,
            durationMs = 1_000_000L,
            positionMs = 1_000_000L - 500L,
        )
        val midEpisode = PlayerPlaybackSnapshot(
            isPlaying = true,
            durationMs = 1_000_000L,
            positionMs = 500_000L,
        )

        assertTrue(shouldSleepAtEpisodeEnd(episode, nearEnd))
        assertFalse(shouldSleepAtEpisodeEnd(episode, midEpisode))
    }

    @Test
    fun unknownDurationDoesNotEndTheEpisodeEarly() {
        val noDuration = PlayerPlaybackSnapshot(isPlaying = true, durationMs = 0L, positionMs = 10_000L)

        assertFalse(shouldSleepAtEpisodeEnd(PlayerSleepTimerOption.END_OF_EPISODE, noDuration))
    }

    @Test
    fun fadeStartsAtTheCurrentVolumeAndReachesSilence() {
        assertEquals(0.8f, sleepTimerFadeVolume(0.8f, SleepTimerFadeDurationMs), 0.0001f)
        assertEquals(0.4f, sleepTimerFadeVolume(0.8f, SleepTimerFadeDurationMs / 2), 0.0001f)
        assertEquals(0f, sleepTimerFadeVolume(0.8f, 0L), 0.0001f)
        assertEquals(0.8f, sleepTimerFadeVolume(0.8f, SleepTimerFadeDurationMs + 5_000L), 0.0001f)
        assertEquals(0f, sleepTimerFadeVolume(0f, SleepTimerFadeDurationMs), 0.0001f)
    }

    @Test
    fun episodeFadeUsesTheTimeLeftInTheEpisode() {
        val episode = PlayerSleepTimerOption.END_OF_EPISODE
        val snapshot = PlayerPlaybackSnapshot(
            isPlaying = true,
            durationMs = 100_000L,
            positionMs = 75_000L,
        )

        assertEquals(25_000L, sleepTimerFadeRemainingMs(episode, snapshot))
        assertEquals(0L, sleepTimerFadeRemainingMs(episode, snapshot.copy(positionMs = 120_000L)))
        assertNull(sleepTimerFadeRemainingMs(episode, snapshot.copy(durationMs = 0L)))
        assertNull(sleepTimerFadeRemainingMs(PlayerSleepTimerOption.MINUTES_15, snapshot))
        assertNull(sleepTimerFadeRemainingMs(null, snapshot))
    }
}
