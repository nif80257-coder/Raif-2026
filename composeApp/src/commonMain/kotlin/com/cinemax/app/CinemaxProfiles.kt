package com.cinemax.app

/**
 * Which profile the stores read and write.
 *
 * The first profile keeps the plain storage keys, so everything saved before
 * profiles existed stays exactly where it was. A profile added later gets a
 * suffix of its own on every per-viewer key, which keeps favorites, resume
 * points, watched episodes and search history apart without touching the
 * add-ons, the source health record or the downloaded files, all of which
 * belong to the device rather than to the person watching.
 */
object CinemaxProfiles {
    /** The profile in force; [MAIN] is the one that was there before profiles. */
    var id: String = MAIN
        private set

    /** First profile. Its keys carry no suffix. */
    const val MAIN = "main"

    /** Appended to a per-viewer storage key; empty for the first profile. */
    val suffix: String get() = if (id == MAIN) "" else ".p" + id

    /** Switches the stores to another profile; a blank id means the first one. */
    fun select(value: String) {
        id = value.ifBlank { MAIN }
    }
}
