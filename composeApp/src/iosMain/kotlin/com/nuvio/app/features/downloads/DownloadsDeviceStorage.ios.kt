package com.nuvio.app.features.downloads

import kotlinx.cinterop.ExperimentalForeignApi
import platform.Foundation.NSFileManager
import platform.Foundation.NSHomeDirectory

@OptIn(ExperimentalForeignApi::class)
internal actual object DownloadsDeviceStorage {
    actual fun freeSpaceBytes(): Long? {
        val attributes = NSFileManager.defaultManager.attributesOfFileSystemForPath(
            NSHomeDirectory(),
            null,
        )
        val value = attributes?.get("NSFileSystemFreeSize")
        return when (value) {
            is Long -> value
            is Number -> value.toLong()
            else -> null
        }
    }
}
