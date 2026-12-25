package com.nuvio.app.core.diagnostics

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LaunchDiagnosticsTest {
    @Test
    fun `the stored state is left alone until two launches have failed`() {
        assertFalse(LaunchDiagnostics.shouldResetStoredState(attempts = 0, wiped = null))
        assertFalse(LaunchDiagnostics.shouldResetStoredState(attempts = 1, wiped = null))
    }

    @Test
    fun `the second failed launch resets the stored state`() {
        assertTrue(LaunchDiagnostics.shouldResetStoredState(attempts = 2, wiped = null))
        assertTrue(LaunchDiagnostics.shouldResetStoredState(attempts = 5, wiped = null))
    }

    @Test
    fun `a streak that already reset the stored state resets it no more`() {
        assertFalse(LaunchDiagnostics.shouldResetStoredState(attempts = 2, wiped = "1"))
        assertFalse(LaunchDiagnostics.shouldResetStoredState(attempts = 7, wiped = "1"))
    }

    @Test
    fun `a launch that reached home and no player has nothing to report`() {
        assertFalse(
            LaunchDiagnostics.shouldReportPreviousLaunch(
                crash = null,
                stage = "compose-start",
                reachedHome = true,
                nowCrash = null,
            ),
        )
    }

    @Test
    fun `a launch that did not reach home still reports where it stopped`() {
        assertTrue(
            LaunchDiagnostics.shouldReportPreviousLaunch(
                crash = null,
                stage = "gate-controller",
                reachedHome = false,
                nowCrash = null,
            ),
        )
    }

    @Test
    fun `a launch that ended in the player reports its last player stage`() {
        assertTrue(
            LaunchDiagnostics.shouldReportPreviousLaunch(
                crash = null,
                stage = "player:file-loaded",
                reachedHome = true,
                nowCrash = null,
            ),
        )
    }

    @Test
    fun `a crash recorded in this launch is reported over home`() {
        assertTrue(
            LaunchDiagnostics.shouldReportPreviousLaunch(
                crash = null,
                stage = "compose-start",
                reachedHome = true,
                nowCrash = "launch step 'profile' failed",
            ),
        )
    }

    @Test
    fun `a player that closed leaves nothing to report`() {
        assertFalse(
            LaunchDiagnostics.shouldReportPreviousLaunch(
                crash = null,
                stage = "left-player",
                reachedHome = true,
                nowCrash = null,
            ),
        )
    }
}
