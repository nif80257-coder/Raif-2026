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
}
