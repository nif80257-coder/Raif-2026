@file:OptIn(kotlin.experimental.ExperimentalNativeApi::class)

package com.nuvio.app.core.diagnostics

import co.touchlab.kermit.Logger

private val crashLog = Logger.withTag("LaunchDiagnostics")

/**
 * Leaves a trail a launch can be diagnosed from on the phone itself.
 *
 * The app cannot be run on a build machine and its crash reports cannot be read from outside the
 * device, so the only witness of a launch that ended is the device. Two things are recorded: the last
 * stage the launch reached, written before each step that can fail on its own, and an uncaught Kotlin
 * exception with the stack it was thrown from. A process stopped without an exception — a watchdog
 * stop, a memory kill, a fault below the runtime — leaves no stack, and the last stage is then what
 * says which part to look at.
 *
 * The hook never swallows the failure: it writes, and the process dies exactly as it would have.
 * Nothing about the app's behaviour changes except that the reason survives it.
 *
 * Installing it also opens the launch: the previous launch's trail is moved aside first, so this one
 * cannot overwrite the record of how the last one ended. It has to happen here rather than at the
 * first stage, because that first stage is exactly the write that would destroy it.
 */
internal fun installCrashHandler() {
    runCatching {
        LaunchDiagnostics.beginLaunch()
        setUnhandledExceptionHook { throwable ->
            runCatching {
                crashLog.e(throwable) { "An uncaught exception ended the launch" }
                LaunchDiagnostics.recordCrash(throwable)
            }
        }
    }
}

/** Records where the launch got to; called at the start of each part that can fail on its own. */
internal fun recordLaunchStage(stage: String) {
    LaunchDiagnostics.recordStage(stage)
}
