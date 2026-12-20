package com.nuvio.app.features.downloads

import com.nuvio.app.core.network.NetworkConnectionType
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class DownloadWifiPolicyTest {
    @Test
    fun wifiOnlyWaitsOnCellularAndAllowsOtherConnections() {
        assertTrue(shouldWaitForWifiDownload(true, NetworkConnectionType.Cellular))
        assertFalse(shouldWaitForWifiDownload(true, NetworkConnectionType.Wifi))
        assertFalse(shouldWaitForWifiDownload(true, NetworkConnectionType.Other))
        assertFalse(shouldWaitForWifiDownload(true, NetworkConnectionType.Offline))
        assertFalse(shouldWaitForWifiDownload(false, NetworkConnectionType.Cellular))
    }
}
