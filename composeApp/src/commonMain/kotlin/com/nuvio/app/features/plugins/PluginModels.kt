package com.nuvio.app.features.plugins

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

internal const val PLUGIN_REPOSITORY_REFRESH_INTERVAL_MS = 6 * 60 * 60 * 1_000L

/**
 * Provider repositories installed automatically the first time a profile has none, so the source
 * list is not empty out of the box.
 *
 * Every entry here is a Nuvio provider repository: its scrapers resolve a title straight to a
 * direct link or an info hash, which is what this app plays, and none of them asks for a debrid
 * account. [ExcludedProviderScraperIds] drops the anime sources they also list, and the very large
 * community repositories (66 and 95 providers) are left out on purpose: every provider is a request
 * on each title, so shipping them would cost more load time than they return.
 *
 * Seeding runs once per profile, so removing a repository afterwards is remembered.
 */
internal val DefaultProviderRepositories: List<String> = listOf(
    // Yoru's Repo — the Nuvio project's own provider list.
    "https://raw.githubusercontent.com/tapframe/nuvio-providers/main/manifest.json",
    // Michat88 Repo — 30 providers, the most-used community list after Yoru's.
    "https://raw.githubusercontent.com/michat88/nuvio-providers/refs/heads/main/manifest.json",
    // Phisher's Repo — three providers, small enough to cost nothing on a load.
    "https://raw.githubusercontent.com/TechEnthusiast47/phisher-nuvio-providers/main/manifest.json",
)

internal fun isPluginRepositoryRefreshDue(
    lastUpdatedEpochMs: Long,
    nowEpochMs: Long,
): Boolean = lastUpdatedEpochMs <= 0L ||
    nowEpochMs - lastUpdatedEpochMs >= PLUGIN_REPOSITORY_REFRESH_INTERVAL_MS

/**
 * Keeps the last working code for providers that remain in a repository manifest but could not be
 * fetched during this refresh, while dropping providers the manifest removed.
 */
internal fun mergeRepositoryScrapers(
    repositoryUrl: String,
    declaredScraperIds: List<String>,
    refreshedScrapers: List<PluginScraper>,
    previousScrapers: List<PluginScraper>,
): List<PluginScraper> {
    val refreshedById = refreshedScrapers.associateBy(PluginScraper::id)
    val previousById = previousScrapers.associateBy(PluginScraper::id)

    return declaredScraperIds.distinct().mapNotNull { scraperId ->
        refreshedById[scraperId]?.takeIf { scraper -> scraper.repositoryUrl == repositoryUrl }
            ?: previousById[scraperId]?.takeIf { scraper -> scraper.repositoryUrl == repositoryUrl }
    }
}

@Serializable
data class PluginManifest(
    val name: String,
    val version: String,
    val description: String? = null,
    val author: String? = null,
    val scrapers: List<PluginManifestScraper> = emptyList(),
)

@Serializable
data class PluginManifestScraper(
    val id: String,
    val name: String,
    val description: String? = null,
    /** Community repositories do not always version each provider; an absent one is not fatal. */
    val version: String = "",
    val filename: String,
    @SerialName("supportedTypes") val supportedTypes: List<String> = listOf("movie", "tv"),
    val enabled: Boolean = true,
    val hasSettings: Boolean = false,
    val logo: String? = null,
    @SerialName("contentLanguage") val contentLanguage: List<String>? = null,
    @SerialName("supportedPlatforms") val supportedPlatforms: List<String>? = null,
    @SerialName("disabledPlatforms") val disabledPlatforms: List<String>? = null,
    val formats: List<String>? = null,
    @SerialName("supportedFormats") val supportedFormats: List<String>? = null,
    @SerialName("supportsExternalPlayer") val supportsExternalPlayer: Boolean? = null,
    val limited: Boolean? = null,
)

data class PluginRepositoryItem(
    val manifestUrl: String,
    val name: String,
    val description: String? = null,
    val version: String? = null,
    val scraperCount: Int = 0,
    val lastUpdated: Long = 0L,
    /** Consecutive refresh failures. Auto refresh rests at three; the manual button still works. */
    val consecutiveRefreshFailures: Int = 0,
    val isRefreshing: Boolean = false,
    val errorMessage: String? = null,
)

data class PluginScraper(
    val id: String,
    val repositoryUrl: String,
    val name: String,
    val description: String,
    val version: String,
    val filename: String,
    val supportedTypes: List<String>,
    val enabled: Boolean,
    val manifestEnabled: Boolean,
    val hasSettings: Boolean = false,
    val logo: String? = null,
    val contentLanguage: List<String> = emptyList(),
    val formats: List<String>? = null,
    val code: String,
) {
    fun supportsType(type: String): Boolean {
        val normalizedType = normalizePluginType(type)
        return supportedTypes.map { normalizePluginType(it) }.contains(normalizedType)
    }
}

data class PluginRuntimeResult(
    val title: String,
    val name: String? = null,
    val url: String,
    val quality: String? = null,
    val size: String? = null,
    val language: String? = null,
    val provider: String? = null,
    val type: String? = null,
    val seeders: Int? = null,
    val peers: Int? = null,
    val infoHash: String? = null,
    val headers: Map<String, String>? = null,
    val subtitles: List<PluginSubtitleResult>? = null,
)

@Serializable
data class PluginSubtitleResult(
    val url: String,
    val language: String,
    val name: String? = null,
    val headers: Map<String, String>? = null
)

data class PluginsUiState(
    val pluginsEnabled: Boolean = true,
    val groupStreamsByRepository: Boolean = false,
    val repositories: List<PluginRepositoryItem> = emptyList(),
    val scrapers: List<PluginScraper> = emptyList(),
    val defaultRepositoriesSeeded: Boolean = false,
    /**
     * How many entries of [DefaultProviderRepositories] have already been offered to this profile.
     *
     * Kept as a count rather than a flag so a later version that bundles one more repository
     * installs just that one: the entries already offered are never handed back to a profile that
     * removed them.
     */
    val defaultRepositoriesSeededCount: Int = 0,
)

sealed interface AddPluginRepositoryResult {
    data class Success(val repository: PluginRepositoryItem) : AddPluginRepositoryResult
    data class Error(val message: String) : AddPluginRepositoryResult
}

@Serializable
internal data class StoredPluginsState(
    val pluginsEnabled: Boolean = true,
    val groupStreamsByRepository: Boolean = false,
    val repositories: List<StoredPluginRepository> = emptyList(),
    val scrapers: List<StoredPluginScraper> = emptyList(),
    val defaultRepositoriesSeeded: Boolean = false,
    val defaultRepositoriesSeededCount: Int = 0,
)

@Serializable
internal data class StoredPluginRepository(
    val manifestUrl: String,
    val name: String,
    val description: String? = null,
    val version: String? = null,
    val scraperCount: Int = 0,
    val lastUpdated: Long = 0L,
    val consecutiveRefreshFailures: Int = 0,
)

@Serializable
internal data class StoredPluginScraper(
    val id: String,
    val repositoryUrl: String,
    val name: String,
    val description: String,
    val version: String,
    val filename: String,
    val supportedTypes: List<String>,
    val enabled: Boolean,
    val manifestEnabled: Boolean,
    val hasSettings: Boolean = false,
    val logo: String? = null,
    val contentLanguage: List<String> = emptyList(),
    val formats: List<String>? = null,
    val code: String? = null,
)

internal data class RestoredPluginScraper(
    val scraper: PluginScraper,
    val requiresMigration: Boolean,
)

internal fun PluginsUiState.toStoredPluginsState(): StoredPluginsState =
    StoredPluginsState(
        pluginsEnabled = pluginsEnabled,
        groupStreamsByRepository = groupStreamsByRepository,
        repositories = repositories.map { repository ->
            StoredPluginRepository(
                manifestUrl = repository.manifestUrl,
                name = repository.name,
                description = repository.description,
                version = repository.version,
                scraperCount = repository.scraperCount,
                lastUpdated = repository.lastUpdated,
                consecutiveRefreshFailures = repository.consecutiveRefreshFailures,
            )
        },
        scrapers = scrapers.map(PluginScraper::toStoredPluginScraper),
        defaultRepositoriesSeeded = defaultRepositoriesSeeded,
        defaultRepositoriesSeededCount = defaultRepositoriesSeededCount,
    )

internal fun PluginScraper.toStoredPluginScraper(): StoredPluginScraper =
    StoredPluginScraper(
        id = id,
        repositoryUrl = repositoryUrl,
        name = name,
        description = description,
        version = version,
        filename = filename,
        supportedTypes = supportedTypes,
        enabled = enabled,
        manifestEnabled = manifestEnabled,
        hasSettings = hasSettings,
        logo = logo,
        contentLanguage = contentLanguage,
        formats = formats,
        code = null,
    )

internal fun StoredPluginScraper.restorePluginScraper(
    loadCachedCode: (String) -> String?,
): RestoredPluginScraper? {
    val cachedCode = loadCachedCode(id)
    val resolvedCode = cachedCode ?: code ?: return null
    return RestoredPluginScraper(
        scraper = PluginScraper(
            id = id,
            repositoryUrl = repositoryUrl,
            name = name,
            description = description,
            version = version,
            filename = filename,
            supportedTypes = supportedTypes,
            enabled = enabled,
            manifestEnabled = manifestEnabled,
            hasSettings = hasSettings,
            logo = logo,
            contentLanguage = contentLanguage,
            formats = formats,
            code = resolvedCode,
        ),
        requiresMigration = code != null,
    )
}

internal fun normalizePluginType(value: String): String =
    when (value.lowercase()) {
        "series", "show", "other" -> "tv"
        else -> value.lowercase()
    }
