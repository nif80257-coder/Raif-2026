package com.nuvio.app.core.diagnostics

/**
 * Records where playback got to on the phone, in the same trail the launch writes.
 *
 * The report used to know only the launch stages, so an app that ended while the player was open
 * had nothing to say: the launch had reached the home screen, and a launch that got there ended
 * where it meant to. The native player writes a stage before each step that can end it — the core
 * created, the screen shown, the file loading, the first frame, playback running, the core tearing
 * down — and once the core is gone [recordPlaybackClosed] records the exit, so the next launch can
 * tell a player that closed from one that was killed while watching.
 */
fun recordPlaybackStage(stage: String) {
    recordLaunchStage("player:$stage")
}

/** Records that the player's native core is gone and the app has left the player screen. */
fun recordPlaybackClosed() {
    recordLaunchStage("left-player")
}
