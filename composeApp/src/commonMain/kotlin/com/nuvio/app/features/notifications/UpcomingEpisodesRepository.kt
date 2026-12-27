package com.nuvio.app.features.notifications

import co.touchlab.kermit.Logger
import com.nuvio.app.core.concurrent.runCatchingCancellable
import com.nuvio.app.core.time.EpisodeReleaseDatePlatform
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
import kotlin.concurrent.Volatile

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

    /** How long the Library's bell waits before it asks the followed shows again. */
    private const val BadgeRefreshIntervalMs = 15 * 60 * 1000L

    private val log = Logger.withTag("UpcomingEpisodes")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val refreshMutex = Mutex()

    private val _uiState = MutableStateFlow(UpcomingEpisodesUiState())
    val uiState: StateFlow<UpcomingEpisodesUiState> = _uiState.asStateFlow()

    private val _newEpisodesCount = MutableStateFlow(0)
    val newEpisodesCount: StateFlow<Int> = _newEpisodesCount.asStateFlow()

    private val _grouping = MutableStateFlow(UpcomingEpisodeGrouping.DATE)
    val grouping: StateFlow<UpcomingEpisodeGrouping> = _grouping.asStateFlow()

    @Volatile
    private var hasLoaded = false
    @Volatile
    private var seenReleaseDate: String? = null
    @Volatile
    private var lastRefreshEpochMs = 0L

    fun ensureLoaded() {
        if (hasLoaded) return
        hasLoaded = true
        seenReleaseDate = UpcomingEpisodesSeenStorage.loadSeenReleaseDate()
        _grouping.value = upcomingEpisodeGroupingFromStored(UpcomingEpisodesGroupingStorage.loadGrouping())
    }

    fun onProfileChanged() {
        resetInMemoryState()
    }

    fun clearLocalState() {
        resetInMemoryState()
        UpcomingEpisodesSeenStorage.saveSeenReleaseDate(null)
        UpcomingEpisodesGroupingStorage.saveGrouping(null)
    }

    private fun resetInMemoryState() {
        hasLoaded = false
        seenReleaseDate = null
        lastRefreshEpochMs = 0L
        _uiState.value = UpcomingEpisodesUiState()
        _newEpisodesCount.value = 0
        _grouping.value = UpcomingEpisodeGrouping.DATE
        ensureLoaded()
    }

    /** Remembers how the viewer chose to arrange the Upcoming screen, for this profile. */
    fun setGrouping(grouping: UpcomingEpisodeGrouping) {
        ensureLoaded()
        if (_grouping.value == grouping) return
        _grouping.value = grouping
        UpcomingEpisodesGroupingStorage.saveGrouping(grouping.storedValue)
    }

    /**
     * The badge check the Library header asks for: refreshes followed shows at most once per
     * [BadgeRefreshIntervalMs], so opening the library does not fetch every show's metadata again
     * on each visit.
     */
    fun refreshForBadge() {
        ensureLoaded()
        val now = EpisodeReleaseDatePlatform.nowEpochMs()
        if (lastRefreshEpochMs > 0L && now - lastRefreshEpochMs < BadgeRefreshIntervalMs) return
        refresh()
    }

    /**
     * Records that the viewer has now seen the episodes on the Upcoming screen: a later refresh
     * counts only episodes releasing after the newest date shown, and the bell badge clears.
     */
    fun markSeen(items: List<UpcomingEpisode> = _uiState.value.items) {
        ensureLoaded()
        val newest = newestUpcomingReleaseDateIso(items)
        val previous = seenReleaseDate
        if (newest != null && (previous == null || newest > previous)) {
            seenReleaseDate = newest
            UpcomingEpisodesSeenStorage.saveSeenReleaseDate(newest)
        }
        _newEpisodesCount.value = 0
    }

    fun refresh() {
        ensureLoaded()
        scope.launch {
            refreshMutex.withLock {
                lastRefreshEpochMs = EpisodeReleaseDatePlatform.nowEpochMs()
                _uiState.value = _uiState.value.copy(isLoading = true, errorMessage = null)
                LibraryRepository.ensureLoaded()
                val followedShows = LibraryRepository.uiState.value.items
                    .filter { item -> isSeriesLibraryType(item.type) }
                if (followedShows.isEmpty()) {
                    _uiState.value = UpcomingEpisodesUiState(isLoading = false)
                    _newEpisodesCount.value = 0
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
                    val sortedEpisodes = sortedUpcomingEpisodes(episodes)
                    _uiState.value = UpcomingEpisodesUiState(
                        isLoading = false,
                        items = sortedEpisodes,
                    )
                    _newEpisodesCount.value = newUpcomingEpisodeCount(sortedEpisodes, seenReleaseDate)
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

/** The top of the bell badge; more new episodes than this show as 99. */
internal const val MaxUpcomingNewEpisodesBadge = 99

/**
 * How many upcoming episodes were added since the viewer last saw the Upcoming screen: those
 * releasing after the newest release date that was shown then. Before the first visit there is no
 * date to compare with, so every listed episode counts as new. The badge never shows more than
 * [MaxUpcomingNewEpisodesBadge].
 */
internal fun newUpcomingEpisodeCount(
    items: List<UpcomingEpisode>,
    seenReleaseDateIso: String?,
): Int {
    val unseen = if (seenReleaseDateIso == null) {
        items
    } else {
        items.filter { it.releaseDateIso > seenReleaseDateIso }
    }
    return unseen.size.coerceAtMost(MaxUpcomingNewEpisodesBadge)
}

/** The newest release date among the episodes on the screen, or null when there are none. */
internal fun newestUpcomingReleaseDateIso(items: List<UpcomingEpisode>): String? =
    items.maxOfOrNull { it.releaseDateIso }
