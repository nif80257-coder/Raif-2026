package com.nuvio.app.features.notifications

import co.touchlab.kermit.Logger
import com.nuvio.app.core.concurrent.runCatchingCancellable
import com.nuvio.app.features.addons.AddonRepository
import com.nuvio.app.features.details.MetaDetailsRepository
import com.nuvio.app.features.library.LibraryItem
import com.nuvio.app.features.library.LibraryRepository
import com.nuvio.app.features.watchprogress.CurrentDateProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withTimeoutOrNull

internal data class UpcomingEpisode(
    val series: LibraryItem,
    val episodeId: String,
    val seasonNumber: Int?,
    val episodeNumber: Int?,
    val episodeTitle: String?,
    val releaseDateIso: String,
)

internal data class UpcomingEpisodesUiState(
    val isLoading: Boolean = true,
    val items: List<UpcomingEpisode> = emptyList(),
    val errorMessage: String? = null,
)

/**
 * Reads the followed series from the saved library and asks each one for the episodes whose
 * release date is today or later, so the Upcoming screen shows what is still ahead.
 */
internal object UpcomingEpisodesRepository {
    private const val metadataFetchConcurrency = 4

    private val log = Logger.withTag("UpcomingEpisodes")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val refreshMutex = Mutex()

    private val _uiState = MutableStateFlow(UpcomingEpisodesUiState())
    val uiState: StateFlow<UpcomingEpisodesUiState> = _uiState.asStateFlow()

    fun refresh() {
        scope.launch {
            refreshMutex.withLock {
                _uiState.value = _uiState.value.copy(isLoading = true, errorMessage = null)
                LibraryRepository.ensureLoaded()
                val followedShows = LibraryRepository.uiState.value.items
                    .filter { item -> isSeriesLibraryType(item.type) }
                if (followedShows.isEmpty()) {
                    _uiState.value = UpcomingEpisodesUiState(isLoading = false)
                } else {
                    AddonRepository.initialize()
                    withTimeoutOrNull(10_000L) {
                        AddonRepository.awaitManifestsLoaded()
                    }

                    val todayIsoDate = CurrentDateProvider.todayIsoDate()
                    val semaphore = Semaphore(metadataFetchConcurrency)
                    val episodes = followedShows
                        .map { show ->
                            scope.async {
                                semaphore.withPermit {
                                    upcomingEpisodesForShow(show, todayIsoDate)
                                }
                            }
                        }
                        .awaitAll()
                        .flatten()
                    _uiState.value = UpcomingEpisodesUiState(
                        isLoading = false,
                        items = sortedUpcomingEpisodes(episodes),
                    )
                }
            }
        }
    }

    private suspend fun upcomingEpisodesForShow(
        show: LibraryItem,
        todayIsoDate: String,
    ): List<UpcomingEpisode> {
        val meta = runCatchingCancellable {
            MetaDetailsRepository.fetch(
                type = show.type,
                id = show.id,
                cacheResult = false,
            )
        }.onFailure { error ->
            log.w { "Failed to resolve metadata for ${show.type}:${show.id}: ${error.message}" }
        }.getOrNull() ?: return emptyList()

        return meta.videos.mapNotNull { episode ->
            val releaseDate = releaseDateIso(episode.released) ?: return@mapNotNull null
            if (releaseDate < todayIsoDate) return@mapNotNull null
            if (episode.season == null && episode.episode == null) return@mapNotNull null
            UpcomingEpisode(
                series = show,
                episodeId = episode.id,
                seasonNumber = episode.season,
                episodeNumber = episode.episode,
                episodeTitle = episode.title.trim().takeIf { it.isNotBlank() },
                releaseDateIso = releaseDate,
            )
        }
    }
}

internal fun sortedUpcomingEpisodes(items: List<UpcomingEpisode>): List<UpcomingEpisode> =
    items.sortedWith(
        compareBy<UpcomingEpisode> { it.releaseDateIso }
            .thenBy { it.series.name.lowercase() }
            .thenBy { it.seasonNumber ?: Int.MAX_VALUE }
            .thenBy { it.episodeNumber ?: Int.MAX_VALUE },
    )

internal fun groupUpcomingEpisodesByDate(
    items: List<UpcomingEpisode>,
): List<Pair<String, List<UpcomingEpisode>>> =
    sortedUpcomingEpisodes(items)
        .groupBy { episode -> episode.releaseDateIso }
        .toList()
