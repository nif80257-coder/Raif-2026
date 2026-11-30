package com.nuvio.app.core.diagnostics

/**
 * Where the launch trail is kept.
 *
 * It has to survive the process, because the thing it records is the process ending, so it is the
 * platform's own small store rather than a field in memory: the stage this launch reached, the
 * uncaught exception of this launch, and — moved aside at the start of the launch — the same two for
 * the one before it.
 */
internal expect object DiagnosticsStorage {
    fun read(key: String): String?
    fun write(key: String, value: String?)
}

/**
 * The trail a launch leaves behind, so a crash can be diagnosed from the phone itself.
 *
 * The app cannot be run on a build machine and its crash reports are not reachable from outside the
 * device, so the only place that knows why a launch ended is the device. A stage is written before
 * each step that could take the process down, and an uncaught exception is written with its stack;
 * after the app comes back up, [report] answers with what the previous launch did and where it
 * stopped. A process killed without an exception — a watchdog stop, a memory kill, a native fault —
 * still leaves the last stage, which is what narrows it to one part of the app.
 *
 * Two launches are kept apart on purpose. This launch writes to its own keys, and [beginLaunch] moves
 * the previous launch's pair aside before the first stage of this one is written; without that the
 * record of where the app died would be overwritten by the launch that came to look for it, and the
 * report would always name a step of the launch that is running now.
 */
internal object LaunchDiagnostics {
    private const val StageKey = "diagnostics.stage"
    private const val CrashKey = "diagnostics.crash"
    private const val PreviousStageKey = "diagnostics.previous_stage"
    private const val PreviousCrashKey = "diagnostics.previous_crash"

    /** The stage recorded before the app knows anything, so a death right here still leaves a mark. */
    private const val BeginStage = "begin"

    private var began = false

    /**
     * Moves the last launch's trail aside, once per process, before anything of this launch is
     * written. Calling it again in the same process does nothing.
     */
    fun beginLaunch() {
        if (began) return
        began = true
        runCatching {
            DiagnosticsStorage.write(PreviousStageKey, DiagnosticsStorage.read(StageKey))
            DiagnosticsStorage.write(PreviousCrashKey, DiagnosticsStorage.read(CrashKey))
            DiagnosticsStorage.write(StageKey, BeginStage)
            DiagnosticsStorage.write(CrashKey, null)
        }
    }

    /** Records where this launch got to. */
    fun recordStage(stage: String) {
        runCatching { DiagnosticsStorage.write(StageKey, stage) }
    }

    /** Records an uncaught exception with the stack it was thrown from. */
    fun recordCrash(throwable: Throwable) {
        val text = buildString {
            append(throwable::class.simpleName ?: "Throwable")
            throwable.message?.takeIf { it.isNotBlank() }?.let { message -> append(": ").append(message) }
            append('\n')
            append(throwable.stackTraceToString())
        }
        recordCrashText(text)
    }

    fun recordCrashText(text: String) {
        runCatching { DiagnosticsStorage.write(CrashKey, text.take(8_000)) }
    }

    /** Where this launch has got to so far, or null before [beginLaunch]. */
    fun currentStage(): String? = runCatching { DiagnosticsStorage.read(StageKey) }.getOrNull()

    /** A failure recorded by this launch, or null when none has been. */
    fun currentCrash(): String? = runCatching { DiagnosticsStorage.read(CrashKey) }.getOrNull()

    /** The last stage the previous launch reached, or null when none was recorded. */
    fun lastStage(): String? = runCatching { DiagnosticsStorage.read(PreviousStageKey) }.getOrNull()

    /** The last uncaught exception of a previous launch, or null when there was none. */
    fun lastCrash(): String? = runCatching { DiagnosticsStorage.read(PreviousCrashKey) }.getOrNull()

    /** Everything known about the previous launch, as the text the gate shows and the user can share. */
    fun report(): String? {
        val crash = lastCrash()
        val stage = lastStage()
        val now = currentStage()
        val nowCrash = currentCrash()
        if (crash.isNullOrBlank() && stage.isNullOrBlank() && nowCrash.isNullOrBlank()) return null
        return buildString {
            if (!crash.isNullOrBlank()) {
                append("آخر انهيار في التشغيل السابق:\n")
                append(crash)
                append("\n\n")
            }
            if (!stage.isNullOrBlank()) {
                append("آخر مرحلة بلغها التشغيل السابق: ")
                append(stage)
            }
            if (!now.isNullOrBlank() && now != BeginStage) {
                append("\nهذا التشغيل وصل إلى: ")
                append(now)
            }
            if (!nowCrash.isNullOrBlank()) {
                // A step that failed in this launch is the one worth reading: the guards keep the
                // app open around it, so the report is now reachable instead of dying with it.
                append("\n\nخطوة فشلت في هذا التشغيل:\n")
                append(nowCrash.take(2_000))
            }
        }.trim()
    }

    /** Forgets both launches, so the next report starts from nothing. */
    fun clear() {
        runCatching {
            DiagnosticsStorage.write(CrashKey, null)
            DiagnosticsStorage.write(StageKey, BeginStage)
            DiagnosticsStorage.write(PreviousCrashKey, null)
            DiagnosticsStorage.write(PreviousStageKey, null)
        }
    }
}
