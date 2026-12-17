package com.nuvio.app.features.addons

import kotlinx.coroutines.sync.Mutex

/**
 * Live sync for installed add-ons and the directories they serve.
 *
 * Stremio add-ons have no push protocol: a manifest URL is just an HTTPS address, and the only way
 * to learn that its owner changed something is to ask again. So "connected" here means the app
 * re-asks on a short cadence while it is running — every [ManifestLiveSyncIntervalMs] for manifests,
 * on every foreground return once that interval has passed, and every
 * [AddonDirectoryRevalidateIntervalMs] while a directory screen stays open. A change on the source
 * then lands here without a relaunch; it never lands while iOS has the app suspended, which no
 * client can promise for an arbitrary add-on host.
 */

/** How often installed manifests are re-fetched while the app stays in the foreground. */
internal const val ManifestLiveSyncIntervalMs = 15L * 60L * 1000L

/** How often an open add-on directory re-fetches its source's listing. */
internal const val AddonDirectoryRevalidateIntervalMs = 5L * 60L * 1000L

/** Storage key of the last live-sync pass, per profile. */
internal const val ADDON_LIVE_SYNC_CACHE = "addon-live-sync"

/**
 * True when a live-sync pass is due: there is an enabled add-on to ask, and the last pass is at
 * least one interval old. A zero timestamp (a profile that has never synced) counts as due. A
 * clock that moved backwards does not: a device whose time was corrected would otherwise
 * re-fetch every manifest on every foreground return until its clock caught up.
 */
internal fun shouldLiveSyncAddons(
    nowMs: Long,
    lastSyncAtMs: Long,
    enabledCount: Int,
): Boolean {
    if (enabledCount <= 0) return false
    return nowMs - lastSyncAtMs >= ManifestLiveSyncIntervalMs
}

/**
 * The startup-cache name holding one directory's last good payload.
 *
 * The name is a stable FNV-1a hash of the source, type and catalog id, so the same directory always
 * reads back its own cache and two directories of one source never overwrite each other.
 */
internal fun addonDirectoryCacheName(
    manifestUrl: String,
    type: String,
    id: String,
): String {
    var hash = 0xcbf29ce484222325uL
    for (byte in "$manifestUrl|$type|$id".encodeToByteArray()) {
        hash = hash xor byte.toUByte().toULong()
        hash *= 0x100000001b3uL
    }
    return "addon_directory_" + hash.toString(16)
}



/** Coalesces overlapping foreground and periodic directory revalidations into one request. */
internal class AddonDirectoryRevalidationGate {
    private val mutex = Mutex()

    suspend fun run(action: suspend () -> Unit) {
        mutex.lock()
        try {
            action()
        } finally {
            mutex.unlock()
        }
    }

    suspend fun runIfIdle(action: suspend () -> Unit): Boolean {
        if (!mutex.tryLock()) return false
        return try {
            action()
            true
        } finally {
            mutex.unlock()
        }
    }
}

/** Prevents a late response for one catalog from replacing the directory now being viewed. */
internal fun isActiveAddonDirectoryRequest(
    currentManifestUrl: String,
    requestedManifestUrl: String,
    activeManifestUrl: String,
    requestedCatalog: AddonCatalogRef,
    activeCatalog: AddonCatalogRef?,
): Boolean = currentManifestUrl == requestedManifestUrl &&
    activeManifestUrl == requestedManifestUrl &&
    activeCatalog == requestedCatalog
