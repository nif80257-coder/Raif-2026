package com.nuvio.app.core.diagnostics

/**
 * How long after the app opens before work nobody is waiting for may start.
 *
 * The first frame is what the viewer waits for once the access code is in: every task that runs beside
 * it takes a share of the same thread, the same radio and the same storage, and none of them is
 * anything the viewer sees. Three seconds is longer than the home screen needs for its first draw on a
 * phone that is still cold, and short enough that a release check or a network watch is never noticed
 * as missing. Deferring them is what gives the launch its first seconds to itself.
 */
internal const val LAUNCH_QUIET_WINDOW_MS = 3_000L
