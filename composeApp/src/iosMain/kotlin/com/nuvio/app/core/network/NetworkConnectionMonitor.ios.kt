package com.nuvio.app.core.network

import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import platform.Network.nw_interface_type_cellular
import platform.Network.nw_interface_type_wifi
import platform.Network.nw_path_get_status
import platform.Network.nw_path_monitor_start
import platform.Network.nw_path_monitor_create
import platform.Network.nw_path_monitor_set_queue
import platform.Network.nw_path_monitor_set_update_handler
import platform.Network.nw_path_status_satisfied
import platform.Network.nw_path_uses_interface_type
import platform.darwin.dispatch_get_main_queue

@OptIn(ExperimentalForeignApi::class)
internal actual object NetworkConnectionMonitor {
    private val _connectionType = MutableStateFlow(NetworkConnectionType.Cellular)
    actual val connectionType: StateFlow<NetworkConnectionType> = _connectionType.asStateFlow()

    private var started = false
    private var monitor: Any? = null

    actual fun ensureStarted() {
        if (started) return
        started = true
        val created = nw_path_monitor_create() ?: return
        monitor = created
        nw_path_monitor_set_update_handler(created) { path ->
            _connectionType.value = when {
                nw_path_get_status(path) != nw_path_status_satisfied -> NetworkConnectionType.Offline
                nw_path_uses_interface_type(path, nw_interface_type_wifi) -> NetworkConnectionType.Wifi
                nw_path_uses_interface_type(path, nw_interface_type_cellular) -> NetworkConnectionType.Cellular
                else -> NetworkConnectionType.Other
            }
        }
        nw_path_monitor_set_queue(created, dispatch_get_main_queue())
        nw_path_monitor_start(created)
    }
}
