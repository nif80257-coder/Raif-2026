package com.cinemax.app.addons

import com.russhwolf.settings.Settings
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

/**
 * Small persistent store backed by the platform's native preferences implementation.
 * Only addon descriptors are stored; credentials and executable plugin code are not.
 */
class AddonSettingsStore(
    private val settings: Settings = Settings(),
    private val json: Json = Json { ignoreUnknownKeys = true }
) {
    fun load(): List<InstalledAddon> {
        val raw = settings.getStringOrNull(ADDONS_KEY) ?: return emptyList()
        val all = runCatching {
            json.decodeFromString(ListSerializer(InstalledAddon.serializer()), raw)
        }.getOrDefault(emptyList())
        return latestAddons(all)
    }

    fun save(addons: List<InstalledAddon>) {
        settings.putString(
            ADDONS_KEY,
            json.encodeToString(ListSerializer(InstalledAddon.serializer()), addons)
        )
    }

    fun clear() {
        settings.remove(ADDONS_KEY)
    }

    private companion object {
        const val ADDONS_KEY = "cinemax.installed.addons.v1"
    }
}

/**
 * One entry per manifest, keeping the latest: installing the same address twice —
 * or an install that wrote it again after a manifest changed — otherwise leaves
 * two rows for one addon, and every title asks it twice.
 */
fun latestAddons(addons: List<InstalledAddon>): List<InstalledAddon> {
    if (addons.size < 2) return addons
    val latest = LinkedHashMap<String, InstalledAddon>(addons.size)
    for (addon in addons) latest[addon.manifestUrl] = addon
    return latest.values.toList()
}
