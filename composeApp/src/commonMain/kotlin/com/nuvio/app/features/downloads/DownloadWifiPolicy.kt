package com.nuvio.app.features.downloads

import com.nuvio.app.core.network.NetworkConnectionType

/** Whether a new or active download has to wait for Wi-Fi instead of using cellular data. */
internal fun shouldWaitForWifiDownload(
    wifiOnlyEnabled: Boolean,
    connectionType: NetworkConnectionType,
): Boolean = wifiOnlyEnabled && connectionType == NetworkConnectionType.Cellular
