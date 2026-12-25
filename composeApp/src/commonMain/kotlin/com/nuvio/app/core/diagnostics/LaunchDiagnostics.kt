package com.nuvio.app.core.diagnostics

import kotlin.time.TimeSource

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
    private const val HomeKey = "diagnostics.home"
    private const val PreviousHomeKey = "diagnostics.previous_home"
    private const val HistoryKey = "diagnostics.history"
    private const val PreviousHistoryKey = "diagnostics.previous_history"
    private const val AttemptKey = "diagnostics.attempt"
    private const val HomeMillisKey = "diagnostics.home_millis"
    private const val PreviousHomeMillisKey = "diagnostics.previous_home_millis"
    private const val StateWipeKey = "diagnostics.state_wipe"

    /** How many stages are kept. Enough to see the shape of a launch, short enough to read. */
    private const val HistoryLimit = 10

    /** The stage recorded before the app knows anything, so a death right here still leaves a mark. */
    private const val BeginStage = "begin"

    /** Prefix of the stages the native player records; see PlaybackTrail in iosMain. */
    private const val PlayerStagePrefix = "player:"

    private var began = false

    /**
     * When this launch began, so every stage it reaches can be read against it.
     *
     * The clock is in memory on purpose: what it measures is one launch, so it must not outlive the
     * process and must not be compared with a launch before it. The mark made when this object is first
     * touched is what a launch that never called [beginLaunch] is measured from.
     */
    private var launchStart = TimeSource.Monotonic.markNow()

    /**
     * Moves the last launch's trail aside, once per process, before anything of this launch is
     * written. Calling it again in the same process does nothing.
     */
    fun beginLaunch() {
        if (began) return
        began = true
        launchStart = TimeSource.Monotonic.markNow()
        runCatching {
            DiagnosticsStorage.write(PreviousStageKey, DiagnosticsStorage.read(StageKey))
            DiagnosticsStorage.write(PreviousCrashKey, DiagnosticsStorage.read(CrashKey))
            DiagnosticsStorage.write(PreviousHomeKey, DiagnosticsStorage.read(HomeKey))
            DiagnosticsStorage.write(PreviousHistoryKey, DiagnosticsStorage.read(HistoryKey))
            DiagnosticsStorage.write(PreviousHomeMillisKey, DiagnosticsStorage.read(HomeMillisKey))
            DiagnosticsStorage.write(HomeMillisKey, null)
            // A launch that did not reach its home screen is one that ended early. Two in a row and the
            // next one starts in a safe start, so the app opens while the cause is still unknown.
            val reachedHome = DiagnosticsStorage.read(PreviousHomeKey) == "1"
            val attempts = if (reachedHome) {
                0
            } else {
                (DiagnosticsStorage.read(AttemptKey)?.toIntOrNull() ?: 0) + 1
            }
            DiagnosticsStorage.write(AttemptKey, attempts.toString())
            if (reachedHome) DiagnosticsStorage.write(StateWipeKey, null)
            DiagnosticsStorage.write(StageKey, BeginStage)
            DiagnosticsStorage.write(CrashKey, null)
            DiagnosticsStorage.write(HomeKey, null)
            DiagnosticsStorage.write(HistoryKey, BeginStage)
        }
    }

    /**
     * Records where this launch got to.
     *
     * The last stage is what a death is read from, but a single name does not say how the launch got
     * there: the short history kept beside it does, and it is what separates a launch that stopped
     * in the middle of the profile switch from one that stopped while the main screen was drawn.
     */
    fun recordStage(stage: String) {
        runCatching {
            DiagnosticsStorage.write(StageKey, stage)
            val kept = DiagnosticsStorage.read(HistoryKey)
                ?.lineSequence()
                ?.filter { it.isNotBlank() }
                ?.toList()
                .orEmpty()
            val elapsed = elapsedMillis()
            val entry = "$stage @${elapsed}ms"
            val next = (kept + entry).takeLast(HistoryLimit)
            DiagnosticsStorage.write(HistoryKey, next.joinToString("\n"))
        }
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

    /**
     * Marks this launch as one that reached the home screen.
     *
     * A launch that got that far ended where it meant to, and the next one does not put a report
     * over the gate for it: a viewer who closed the app from their home does not come back to a
     * crash notice. Unlike the stage, which keeps moving, this is written once and never
     * overwritten.
     */
    fun recordHomeReached() {
        runCatching {
            DiagnosticsStorage.write(HomeKey, "1")
            DiagnosticsStorage.write(HomeMillisKey, elapsedMillis().toString())
            // The streak is over, so the next one may reset the stored state again.
            DiagnosticsStorage.write(StateWipeKey, null)
        }
    }

    /** Milliseconds since this launch began. */
    private fun elapsedMillis(): Long = launchStart.elapsedNow().inWholeMilliseconds

    /** Whether the previous launch reached the home screen. */
    private fun lastLaunchReachedHome(): Boolean =
        runCatching { DiagnosticsStorage.read(PreviousHomeKey) }.getOrNull() == "1"

    /**
     * How many launches in a row ended before the home screen, or zero when the last one reached it.
     *
     * It is what a safe start is decided by: the app cannot read its own crash reports from outside
     * the phone, so after two launches that ended early it starts in a way that opens first and
     * switches profiles slowly, instead of ending again before anything is drawn.
     */
    fun consecutiveFailedLaunches(): Int =
        runCatching { DiagnosticsStorage.read(AttemptKey)?.toIntOrNull() ?: 0 }.getOrDefault(0)

    /**
     * Whether this launch is the one that drops the stored state.
     *
     * The decision is made here, once per streak of failures, and not by the caller: the state is
     * reset by the second failure in a row, and a launch after it must not reset it again. Resetting
     * it on every launch of the streak is what lost the viewer's profiles, add-ons and settings over
     * and over while a launch was still ending early, and what brought the access-code gate back with
     * nothing behind it every time.
     */
    fun shouldWipeStoredState(): Boolean =
        runCatching {
            shouldResetStoredState(
                attempts = consecutiveFailedLaunches(),
                wiped = DiagnosticsStorage.read(StateWipeKey),
            )
        }.getOrDefault(false)

    /**
     * Whether a launch that failed [attempts] times in a row, with the stored state already reset when
     * [wiped] is `"1"`, is the one that resets it.
     */
    internal fun shouldResetStoredState(attempts: Int, wiped: String?): Boolean =
        attempts >= 2 && wiped != "1"

    /**
     * Records that the stored state was reset in this streak.
     *
     * It is written before the reset itself, not after: a reset that ends the launch must not be
     * attempted again by the next launch, or the viewer's profiles are dropped a third time.
     */
    fun markStoredStateWiped() {
        runCatching { DiagnosticsStorage.write(StateWipeKey, "1") }
    }

    /** Whether the stored state was already reset in this streak of failures. */
    private fun storedStateWipedInStreak(): Boolean =
        runCatching { DiagnosticsStorage.read(StateWipeKey) }.getOrNull() == "1"

    /** The last stage the previous launch reached, or null when none was recorded. */
    fun lastStage(): String? = runCatching { DiagnosticsStorage.read(PreviousStageKey) }.getOrNull()

    /** The last uncaught exception of a previous launch, or null when there was none. */
    fun lastCrash(): String? = runCatching { DiagnosticsStorage.read(PreviousCrashKey) }.getOrNull()

    /** The stages the previous launch passed through, oldest first, or null when none was recorded. */
    fun lastHistory(): List<String> =
        runCatching { DiagnosticsStorage.read(PreviousHistoryKey) }
            .getOrNull()
            ?.lineSequence()
            ?.filter { it.isNotBlank() }
            ?.toList()
            .orEmpty()

    /**
     * Whether what the previous launch left is worth a report.
     *
     * A launch that reached its home screen and stopped there ended where it meant to, so it has
     * nothing to say. One that went on to open the player did not: an app that ended while the
     * player was open leaves its last player stage behind even when no exception was recorded — a
     * native fault or a watchdog stop writes no stack — so that stage is the only witness, and it
     * is reported. A player that closed writes the stage the exit leaves in its place, which is
     * not a player stage, and is again nothing to report.
     */
    internal fun shouldReportPreviousLaunch(
        crash: String?,
        stage: String?,
        reachedHome: Boolean,
        nowCrash: String?,
    ): Boolean {
        if (!nowCrash.isNullOrBlank()) return true
        if (!crash.isNullOrBlank()) return true
        if (stage.isNullOrBlank()) return false
        if (stage.startsWith(PlayerStagePrefix)) return true
        return !reachedHome
    }

    /** Everything known about the previous launch, as the text the gate shows and the user can share. */
    fun report(): String? {
        val crash = lastCrash()
        val stage = lastStage()
        val now = currentStage()
        val nowCrash = currentCrash()
        if (
            !shouldReportPreviousLaunch(
                crash = crash,
                stage = stage,
                reachedHome = lastLaunchReachedHome(),
                nowCrash = nowCrash,
            )
        ) return null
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
            val history = lastHistory()
            if (history.size > 1) {
                append("\n\nمراحل التشغيل السابق بالترتيب، مع الزمن من بداية التشغيل:\n")
                append(history.joinToString("\n"))
            }
            val homeMillis = runCatching { DiagnosticsStorage.read(PreviousHomeMillisKey) }.getOrNull()
            if (!homeMillis.isNullOrBlank()) {
                append("\n\nزمن الإقلاع كاملًا في التشغيل السابق: ")
                append(homeMillis)
                append("ms")
            }
            if (!now.isNullOrBlank() && now != BeginStage) {
                append("\nهذا التشغيل وصل إلى: ")
                append(now)
            }
            val attempts = consecutiveFailedLaunches()
            if (attempts >= 2) {
                append("\n\nوضع البدء الآمن: ")
                append(attempts)
                append(" تشغيلًا متتاليًا لم يصل إلى الشاشة الرئيسية، فتبدأ المصادر بتمهّل حتى ينجح تشغيل.")
            }
            if (attempts >= 2 && storedStateWipedInStreak()) {
                // The state was reset once in this streak and the launch still ended: resetting it
                // again would only lose the viewer's data a second time.
                append("\nوقد أُعيد ضبط الحالة المحفوظة مرة واحدة في هذه السلسلة، فلا تُمسح مرة أخرى قبل أن ينجح تشغيل.")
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
            DiagnosticsStorage.write(HomeKey, null)
            DiagnosticsStorage.write(PreviousHomeKey, null)
            DiagnosticsStorage.write(HistoryKey, BeginStage)
            DiagnosticsStorage.write(PreviousHistoryKey, null)
            DiagnosticsStorage.write(HomeMillisKey, null)
            DiagnosticsStorage.write(PreviousHomeMillisKey, null)
            DiagnosticsStorage.write(StateWipeKey, null)
        }
    }
}
