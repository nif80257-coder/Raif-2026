package com.nuvio.app.core.log

import co.touchlab.kermit.LogWriter
import co.touchlab.kermit.Logger
import co.touchlab.kermit.Severity
import platform.Foundation.NSLog

/**
 * Puts every app log line in the unified log, so a device diagnostic can carry it out.
 *
 * Kermit drops its events when no writer is installed, which is why an iPhone had no record of
 * why an add-on, a source or a download failed: the app knew, and said nothing anywhere it could
 * be read. `NSLog` writes to the same store Console and `log collect` read, tagged with the
 * component that logged it, so a log from the phone can answer what the screen cannot.
 */
internal object UnifiedLogWriter : LogWriter() {
    override fun log(
        severity: Severity,
        message: String,
        tag: String,
        throwable: Throwable?,
    ) {
        val line = buildString {
            append(severity.name.lowercase())
            append(' ')
            append(tag.ifBlank { "Raif" })
            append(": ")
            append(message)
            if (throwable != null) {
                append(" | ")
                append(throwable::class.simpleName.orEmpty())
                append(": ")
                append(throwable.message.orEmpty())
            }
        }
        NSLog("%@", line)
    }
}

/** Installed from the iOS entry point; installing it twice would only duplicate every line. */
internal fun installUnifiedLogWriter() {
    Logger.setLogWriters(UnifiedLogWriter)
}
