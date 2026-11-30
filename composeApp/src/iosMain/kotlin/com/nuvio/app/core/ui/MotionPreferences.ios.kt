package com.nuvio.app.core.ui

import platform.UIKit.UIAccessibilityIsReduceMotionEnabled

actual fun platformReduceMotionEnabled(): Boolean = UIAccessibilityIsReduceMotionEnabled()
