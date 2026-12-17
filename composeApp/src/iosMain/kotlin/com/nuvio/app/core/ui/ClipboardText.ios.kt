package com.nuvio.app.core.ui

import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.platform.ClipEntry

/**
 * Wraps plain text as the pasteboard item iOS takes.
 *
 * Compose marks the text entry experimental because it wraps the plain-text kind of a pasteboard
 * item only, not a file or an image; this app copies text only, so that is the whole of what the
 * opt-in covers here.
 */
@OptIn(ExperimentalComposeUiApi::class)
internal actual fun plainTextClipEntry(text: String): ClipEntry = ClipEntry.withPlainText(text)
