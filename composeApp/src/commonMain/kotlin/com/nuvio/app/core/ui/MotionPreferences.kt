package com.nuvio.app.core.ui

import androidx.compose.runtime.staticCompositionLocalOf

/**
 * Whether the system asks the interface to hold its motion back: iOS "Reduce Motion" under
 * Settings → Accessibility → Motion. Decorative movement — a shimmer sweeping a skeleton, a
 * gradient travelling along a badge, a background that drifts — reads this before it starts.
 *
 * A progress indicator that tells the viewer something is still working keeps turning, the way
 * the system's own activity indicator does; what stops is motion that is only there for texture.
 */
expect fun platformReduceMotionEnabled(): Boolean

/**
 * [platformReduceMotionEnabled] as the composition sees it, provided by [NuvioTheme]. Outside the
 * theme it is false, so a preview keeps drawing the motion it is meant to show.
 */
internal val LocalReduceMotion = staticCompositionLocalOf { false }
