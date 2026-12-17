package com.nuvio.app.core.ui

import coil3.ImageLoader
import coil3.PlatformContext
import coil3.disk.DiskCache
import coil3.memory.MemoryCache
import kotlinx.cinterop.ExperimentalForeignApi
import okio.Path.Companion.toPath
import platform.Foundation.NSCachesDirectory
import platform.Foundation.NSFileManager
import platform.Foundation.NSHomeDirectory

@OptIn(ExperimentalForeignApi::class)
internal actual fun ImageLoader.Builder.configurePlatformImageLoader(context: PlatformContext): ImageLoader.Builder {
    // A media app opens thousands of posters and backdrops over its life: cap the memory
    // cache at a quarter of the heap and bound the disk cache at 150 MB so the same
    // artwork is not refetched on every cold start, without growing without limit.
    // The disk directory is the system's caches folder, which iOS may purge under
    // storage pressure — exactly the right place for artwork.
    val cachesDirectory = NSFileManager.defaultManager.URLForDirectory(
        directory = NSCachesDirectory,
        inDomain = 1uL, // NSUserDomainMask
        appropriateForURL = null,
        create = true,
        error = null,
    )?.path ?: "${NSHomeDirectory()}/Library/Caches"
    return memoryCache {
        MemoryCache.Builder()
            .maxSizePercent(context, 0.25)
            .build()
    }.diskCache {
        DiskCache.Builder()
            .directory("$cachesDirectory/coil3".toPath())
            .maxSizeBytes(150L * 1024L * 1024L)
            .build()
    }
}

internal actual val platformProvidesImageLoader: Boolean = false