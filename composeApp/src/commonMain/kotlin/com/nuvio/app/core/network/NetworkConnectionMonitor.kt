package com.nuvio.app.core.network

import kotlinx.coroutines.flow.StateFlow

/** The kind of connection the device is using right now. */
internal enum class NetworkConnectionType {
    Wifi,
    Cellular,
    Other,
    Offline,
}

/**
 * Watches the device's active path so a download can wait for Wi-Fi instead of using cellular data.
 *
 * The type starts as [NetworkConnectionType.Cellular] on purpose: a download that starts before the
 * first path update is held back on Wi-Fi for a moment and then resumes, while one started on
 * cellular never touches the network before the monitor says the path is Wi-Fi.
 */
internal expect object NetworkConnectionMonitor {
    val connectionType: StateFlow<NetworkConnectionType>

    /** Starts watching the path once; later calls do nothing. */
    fun ensureStarted()
}
