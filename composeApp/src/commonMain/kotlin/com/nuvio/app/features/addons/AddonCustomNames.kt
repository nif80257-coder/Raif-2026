package com.nuvio.app.features.addons

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put

/**
 * The names a viewer gave the installed sources, kept between launches.
 *
 * Renaming a source already writes it to the account rows (`user_addons.name`), but the local
 * list kept only the URLs and the enabled switches. A phone that was offline at the next launch,
 * or a viewer without an account, read the manifest name again for every source they had named —
 * and a copy of the source settings from another profile had no names to copy.
 *
 * Stored per profile, keyed by the manifest URL, exactly like the enabled switches beside it.
 */
internal object AddonCustomNames {
    private const val CACHE_NAME = "addon-custom-names"

    fun load(profileId: Int): Map<String, String> =
        AddonStorage.loadStartupCache(profileId, CACHE_NAME)
            ?.let(::decode)
            ?: emptyMap()

    fun save(profileId: Int, names: Map<String, String>) {
        AddonStorage.saveStartupCache(profileId, CACHE_NAME, encode(names))
    }

    /** Forgets every name of [profileId], used when the profile's local data is cleared. */
    fun clear(profileId: Int) {
        AddonStorage.saveStartupCache(profileId, CACHE_NAME, encode(emptyMap()))
    }

    private fun decode(payload: String): Map<String, String> =
        runCatching {
            Json.parseToJsonElement(payload).jsonObject.entries
                .mapNotNull { (manifestUrl, element) ->
                    val name = (element as? JsonPrimitive)?.contentOrNull
                        ?.trim()
                        ?.takeIf(String::isNotEmpty)
                    name?.let { manifestUrl to it }
                }
                .toMap()
        }.getOrDefault(emptyMap())

    private fun encode(names: Map<String, String>): String =
        buildJsonObject {
            names.forEach { (manifestUrl, name) -> put(manifestUrl, JsonPrimitive(name)) }
        }.toString()
}
