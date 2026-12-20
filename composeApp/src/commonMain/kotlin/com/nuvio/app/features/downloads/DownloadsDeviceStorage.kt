package com.nuvio.app.features.downloads

/** Device storage the downloads screen reads; no profile state lives here. */
internal expect object DownloadsDeviceStorage {
    /** Free bytes on the device's main storage, or null when the system does not report it. */
    fun freeSpaceBytes(): Long?
}
