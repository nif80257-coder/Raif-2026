package com.nuvio.app.features.player

import com.nuvio.app.features.addons.AddonStorage

/** Prefix of the per-title startup cache entries that hold the remembered provider filter. */
internal const val PlayerProviderFilterStartupCachePrefix = "startup_cache_player-provider-filter:"

/**
 * Remembers, per profile and title, which provider was picked in the player's sources sheet.
 *
 * The choice is keyed by the title the sources belong to, so a series keeps one filter across
 * all its episodes. Choosing "All" stores an empty value, which [load] reads as no filter.
 */
internal object PlayerProviderFilterMemory {
    private const val CacheNamePrefix = "player-provider-filter:"

    fun load(profileId: Int, titleKey: String): String? {
        val key = titleKey.trim().takeIf { it.isNotBlank() } ?: return null
        return storedProviderFilter(AddonStorage.loadStartupCache(profileId, "$CacheNamePrefix$key"))
    }

    fun save(profileId: Int, titleKey: String, addonId: String?) {
        val key = titleKey.trim().takeIf { it.isNotBlank() } ?: return
        AddonStorage.saveStartupCache(profileId, "$CacheNamePrefix$key", addonId?.trim().orEmpty())
    }
}

/** The title a sources sheet belongs to: the series for an episode, the item itself otherwise. */
internal fun providerFilterTitleKey(type: String, parentMetaId: String?, videoId: String): String? {
    val titleId = parentMetaId?.trim()?.takeIf { it.isNotBlank() }
        ?: videoId.trim().takeIf { it.isNotBlank() }
        ?: return null
    val contentType = type.trim().lowercase()
    return if (contentType.isBlank()) titleId else "$contentType:$titleId"
}

/** Reads a stored choice: a blank value means "All" and restores no filter. */
internal fun storedProviderFilter(raw: String?): String? =
    raw?.trim()?.takeIf { it.isNotBlank() }

/** The remembered provider, when the loaded groups still offer it. */
internal fun restoredProviderFilter(
    rememberedAddonId: String?,
    availableAddonIds: Collection<String>,
): String? = rememberedAddonId
    ?.trim()
    ?.takeIf { it.isNotBlank() && it in availableAddonIds }
