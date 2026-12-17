package com.nuvio.app.features.addons

/**
 * Applies another profile's source settings to the installed list.
 *
 * The sources both profiles share take that profile's order and the names it gave them; a source
 * only this profile has stays at the end as it is, with its own name. Nothing is installed or
 * removed, and a source's enabled switch belongs to the profile it is in, so it is not copied.
 */
internal fun copiedSourceSettings(
    active: List<ManagedAddon>,
    sourceOrder: List<String>,
    sourceNames: Map<String, String>,
): List<ManagedAddon> {
    if (active.isEmpty()) return active
    val rank = sourceOrder.distinct().withIndex().associate { (index, url) -> url to index }
    val shared = active
        .filter { addon -> addon.manifestUrl in rank }
        .sortedBy { addon -> rank.getValue(addon.manifestUrl) }
    val sharedManifestUrls = shared.mapTo(mutableSetOf(), ManagedAddon::manifestUrl)
    val ordered = shared + active.filter { addon -> addon.manifestUrl !in sharedManifestUrls }
    return ordered.map { addon ->
        if (addon.manifestUrl !in sharedManifestUrls) return@map addon
        val sourceName = sourceNames[addon.manifestUrl]?.trim()?.takeIf(String::isNotEmpty)
        val normalized = sourceName?.takeIf { it != addon.manifest?.name }
        if (addon.userSetName == normalized) addon else addon.copy(userSetName = normalized)
    }
}
