package com.cinemax.app.core

/**
 * Where a secret is kept at rest: the Keychain on iOS, never the settings file.
 *
 * [name] is stable and namespaced by the caller, so two settings never share an
 * item. A read returns null when the item is absent *or* the store refused to
 * answer; a write of null removes it. A refusal must not crash a screen — a key
 * that cannot be read is a key the viewer types again, not a launch failure.
 */
expect object SecretStore {
    fun read(name: String): String?

    /** True when the value was written (or removed) and read back next time. */
    fun write(name: String, value: String?): Boolean
}
