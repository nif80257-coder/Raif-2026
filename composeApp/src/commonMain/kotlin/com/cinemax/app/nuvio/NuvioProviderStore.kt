package com.cinemax.app.nuvio

import com.cinemax.app.core.SecretStore
import com.russhwolf.settings.Settings
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

/** Persists installed Nuvio repositories, enabled providers and the optional TMDB key. */
class NuvioProviderStore(
    private val settings: Settings = Settings(),
    private val json: Json = Json { ignoreUnknownKeys = true }
) {
    fun loadRepositories(): List<InstalledNuvioRepository> = runCatching {
        json.decodeFromString(
            ListSerializer(InstalledNuvioRepository.serializer()),
            settings.getString(REPOSITORIES, "[]")
        )
    }.getOrDefault(emptyList())

    fun saveRepositories(repositories: List<InstalledNuvioRepository>) {
        settings.putString(
            REPOSITORIES,
            json.encodeToString(ListSerializer(InstalledNuvioRepository.serializer()), repositories)
        )
    }

    fun loadEnabledProviders(): Set<String> =
        settings.getStringOrNull(ENABLED)?.split('\n')?.filter { it.isNotBlank() }?.toSet() ?: emptySet()

    fun saveEnabledProviders(keys: Set<String>) {
        settings.putString(ENABLED, keys.sorted().joinToString("\n"))
    }

    fun loadTmdbApiKey(): String {
        // The Keychain first. The settings value is what an earlier build wrote,
        // and it is moved into the Keychain once, then removed from the file.
        val stored = SecretStore.read(TMDB_SECRET)?.trim()
        if (!stored.isNullOrEmpty()) return stored
        val legacy = settings.getString(TMDB_KEY, "").trim()
        if (legacy.isNotEmpty() && SecretStore.write(TMDB_SECRET, legacy)) {
            settings.remove(TMDB_KEY)
        }
        return legacy
    }

    fun saveTmdbApiKey(value: String) {
        val trimmed = value.trim()
        if (trimmed.isEmpty()) {
            SecretStore.write(TMDB_SECRET, null)
            settings.remove(TMDB_KEY)
            return
        }
        if (SecretStore.write(TMDB_SECRET, trimmed)) {
            settings.remove(TMDB_KEY)
        } else {
            // A Keychain that refuses must not lose what the viewer typed: the
            // key stays in the settings file until a later write succeeds.
            settings.putString(TMDB_KEY, trimmed)
        }
    }

    fun loadTmdbId(itemId: String): String? =
        loadTmdbIds()[itemId] ?: settings.getStringOrNull("$TMDB_CACHE_PREFIX$itemId")

    fun saveTmdbId(itemId: String, tmdbId: String) {
        val ids = loadTmdbIds().toMutableMap()
        ids[itemId] = tmdbId
        settings.putString(TMDB_IDS, encodeTmdbIds(trimmedTmdbIds(ids, MAX_TMDB_IDS)))
        // The one-key-per-title record an earlier build wrote goes as it is seen:
        // a key for every title ever opened is what grew the settings file.
        settings.remove("$TMDB_CACHE_PREFIX$itemId")
    }

    private fun loadTmdbIds(): Map<String, String> =
        decodeTmdbIds(settings.getStringOrNull(TMDB_IDS) ?: "")

    private companion object {
        const val REPOSITORIES = "cinemax.nuvio.repositories.v1"
        const val ENABLED = "cinemax.nuvio.enabled.v1"
        const val TMDB_KEY = "cinemax.nuvio.tmdb.key"
        /** The Keychain item the TMDB key lives in; the settings key above is the fallback. */
        const val TMDB_SECRET = "tmdb.apiKey"
        const val TMDB_CACHE_PREFIX = "cinemax.nuvio.tmdb.id."
        const val TMDB_IDS = "cinemax.nuvio.tmdb.ids.v1"
        const val MAX_TMDB_IDS = 400
    }
}

/**
 * The TMDB ids kept on the device, bounded: the app resolves one for every title
 * it opens, and keeping all of them forever grew the settings file with no limit.
 * The newest [limit] stay and the oldest are dropped.
 */
fun trimmedTmdbIds(ids: Map<String, String>, limit: Int = 400): Map<String, String> {
    if (limit <= 0) return emptyMap()
    if (ids.size <= limit) return ids
    val newest = ids.entries.toList().takeLast(limit)
    val kept = LinkedHashMap<String, String>(limit)
    for ((key, value) in newest) kept[key] = value
    return kept
}

/** The ids as one line each, "tt1234567=550": a map of pairs without a JSON blob. */
fun encodeTmdbIds(ids: Map<String, String>): String =
    ids.entries.joinToString("\n") { (key, value) -> "$key=$value" }

/** Reads what [encodeTmdbIds] wrote, keeping every well-formed line and no other. */
fun decodeTmdbIds(raw: String): Map<String, String> {
    val ids = LinkedHashMap<String, String>()
    for (line in raw.split('\n')) {
        val separator = line.indexOf('=')
        if (separator <= 0) continue
        val key = line.substring(0, separator).trim()
        val value = line.substring(separator + 1).trim()
        if (key.isEmpty() || value.isEmpty()) continue
        ids[key] = value
    }
    return ids
}
