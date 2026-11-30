package com.nuvio.app.core.diagnostics

import platform.Foundation.NSUserDefaults

internal actual object DiagnosticsStorage {
    private fun key(name: String): String = "raif.$name"

    actual fun read(key: String): String? =
        NSUserDefaults.standardUserDefaults.stringForKey(key(key))

    actual fun write(key: String, value: String?) {
        if (value == null) {
            NSUserDefaults.standardUserDefaults.removeObjectForKey(key(key))
        } else {
            NSUserDefaults.standardUserDefaults.setObject(value, forKey = key(key))
        }
    }
}
