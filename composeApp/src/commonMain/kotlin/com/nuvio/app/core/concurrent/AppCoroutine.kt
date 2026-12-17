package com.nuvio.app.core.concurrent

import com.nuvio.app.core.diagnostics.LaunchDiagnostics
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob

/**
 * A scope whose uncaught failure is recorded instead of ending the process.
 *
 * On Kotlin/Native an exception that escapes a coroutine and reaches the default handler terminates
 * the app (KT-79909): the runtime calls `abort()`, so the Kotlin crash hook never produces a stack the
 * app can show, Xcode prints nothing, and the process is simply gone. Every store in this project runs
 * on a scope of its own, and a scope is the one place such an exception can be caught before that
 * handler sees it — so each scope records the failure in the launch trail, which is the only witness a
 * closed app has, and the store that failed keeps the rest of the app alive.
 *
 * A `SupervisorJob` is kept so one failed child does not cancel its siblings; the handler is this
 * scope's, not a global one, because a global handler cannot stop the termination in Kotlin/Native.
 */
internal fun appScope(dispatcher: CoroutineDispatcher): CoroutineScope =
    CoroutineScope(
        SupervisorJob() + dispatcher + CoroutineExceptionHandler { _, throwable ->
            runCatching {
                LaunchDiagnostics.recordCrashText(
                    "uncaught in coroutine: ${throwable::class.simpleName}: ${throwable.message}",
                )
            }
        },
    )
