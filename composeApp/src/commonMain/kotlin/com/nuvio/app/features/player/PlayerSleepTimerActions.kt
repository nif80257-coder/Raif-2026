package com.nuvio.app.features.player

import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

internal fun PlayerScreenRuntime.openSleepTimerModal() {
    showSleepTimerModal = true
    controlsVisible = true
}

internal fun PlayerScreenRuntime.startSleepTimer(option: PlayerSleepTimerOption) {
    restoreSleepTimerVolume()
    sleepTimerJob?.cancel()
    sleepTimerJob = null
    PlayerSleepTimerSession.lastOption = option
    sleepTimerOption = option
    sleepTimerLocked = false
    showSleepTimerModal = false

    val minutes = option.minutes
    if (minutes == null) {
        sleepTimerRemainingMs = null
        return
    }

    val totalMs = minutes * 60_000L
    sleepTimerRemainingMs = totalMs
    sleepTimerJob = scope.launch {
        var remaining = totalMs
        while (remaining > 0L) {
            delay(SleepTimerTickMs)
            remaining = (remaining - SleepTimerTickMs).coerceAtLeast(0L)
            sleepTimerRemainingMs = remaining
            updateSleepTimerFade(remaining)
        }
        sleepTimerJob = null
        expireSleepTimer()
    }
}

internal fun PlayerScreenRuntime.cancelSleepTimer() {
    restoreSleepTimerVolume()
    sleepTimerJob?.cancel()
    sleepTimerJob = null
    sleepTimerOption = null
    sleepTimerRemainingMs = null
    showSleepTimerModal = false
}

/** Stops playback for the timer and leaves the clean sleep screen up. */
internal fun PlayerScreenRuntime.expireSleepTimer() {
    sleepTimerOption = null
    sleepTimerRemainingMs = null
    showSleepTimerModal = false
    shouldPlay = false
    playerController?.pause()
    restoreSleepTimerVolume()
    controlsVisible = false
    pausedOverlayVisible = false
    sleepTimerLocked = true
}

internal fun PlayerScreenRuntime.resumeFromSleepTimer() {
    restoreSleepTimerVolume()
    sleepTimerLocked = false
    shouldPlay = true
    playerController?.play()
    controlsVisible = true
}

internal fun PlayerScreenRuntime.setSleepTimerFadeOutEnabled(enabled: Boolean) {
    playerSettingsUiState = playerSettingsUiState.copy(sleepTimerFadeOutEnabled = enabled)
    PlayerSettingsRepository.setSleepTimerFadeOutEnabled(enabled)
    if (enabled) {
        updateSleepTimerFade(currentSleepTimerFadeRemainingMs())
    } else {
        restoreSleepTimerVolume()
    }
}

internal fun PlayerScreenRuntime.currentSleepTimerFadeRemainingMs(): Long? =
    sleepTimerRemainingMs ?: sleepTimerFadeRemainingMs(sleepTimerOption, playbackSnapshot)

internal fun PlayerScreenRuntime.updateSleepTimerFade(remainingMs: Long?) {
    val enabled = playerSettingsUiState.sleepTimerFadeOutEnabled
    if (!enabled || remainingMs == null || remainingMs > SleepTimerFadeDurationMs) {
        restoreSleepTimerVolume()
        return
    }
    val controller = gestureController ?: return
    val startVolume = sleepTimerFadeStartVolume
        ?: controller.currentVolume()?.fraction?.coerceIn(0f, 1f)?.also {
            sleepTimerFadeStartVolume = it
        }
        ?: return
    controller.setVolume(sleepTimerFadeVolume(startVolume, remainingMs))
}

internal fun PlayerScreenRuntime.restoreSleepTimerVolume() {
    val startVolume = sleepTimerFadeStartVolume ?: return
    sleepTimerFadeStartVolume = null
    gestureController?.setVolume(startVolume)
}
