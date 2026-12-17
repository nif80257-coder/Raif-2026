package com.nuvio.app.core.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.Clipboard
import androidx.compose.ui.platform.LocalClipboard
import com.nuvio.app.core.concurrent.runCatchingCancellable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * Hands out the copy of text to the system clipboard that a composable may ask for.
 *
 * The platform takes the text as a [ClipEntry] from a suspending call, so a click handler cannot
 * write to it and still be a click handler. The copier starts the write on the composition's own
 * scope, and every screen below only names the text.
 */
@Composable
internal fun rememberClipboardCopier(): ClipboardCopier {
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    return remember(clipboard, scope) { ClipboardCopier(clipboard, scope) }
}

/**
 * Writes text to the system clipboard, on the scope of the composable that remembered it.
 *
 * A pasteboard that refuses the write (the system may be busy with another copy) leaves the text
 * where it was rather than ending the click that asked for it: nothing on these screens is worth a
 * crash, and the viewer taps again. [onResult] is what tells the screens that say so.
 */
internal class ClipboardCopier internal constructor(
    private val clipboard: Clipboard,
    private val scope: CoroutineScope,
) {
    /** Starts the write; the caller is not told whether the pasteboard took the text. */
    fun copy(text: String) {
        copy(text) {}
    }

    /** Starts the write and calls [onResult] once the platform answered. */
    fun copy(text: String, onResult: suspend (Boolean) -> Unit) {
        scope.launch {
            val written = runCatchingCancellable {
                clipboard.setClipEntry(plainTextClipEntry(text))
            }.isSuccess
            onResult(written)
        }
    }
}

/**
 * Wraps plain text as the platform's clip entry.
 *
 * Each platform wraps the string in its own pasteboard object (a `UIPasteboard` item on iOS, a
 * `ClipData` on Android), so the entry is made where that platform is, and the shared code above
 * only names the text.
 */
internal expect fun plainTextClipEntry(text: String): ClipEntry
