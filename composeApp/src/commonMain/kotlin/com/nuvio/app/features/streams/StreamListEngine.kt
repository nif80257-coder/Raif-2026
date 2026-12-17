package com.nuvio.app.features.streams

import co.touchlab.kermit.Logger
import com.nuvio.app.features.addons.AddonFailureMemory
import com.nuvio.app.features.addons.AddonSilentSourceMemory
import com.nuvio.app.features.addons.buildAddonResourceUrl
import com.nuvio.app.features.plugins.PluginRepository
import com.nuvio.app.features.plugins.PluginScraperHealth
import com.nuvio.app.features.plugins.pluginContentId
import com.nuvio.app.features.servers.ServerStreamSource
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.withPermit
import kotlin.time.TimeSource
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.addon_source_unreachable
import nuvio.composeapp.generated.resources.streams_failed_to_load_scraper
import org.jetbrains.compose.resources.getString

/**
 * Shared source-loading pipeline used by the source sheet and the player's source panels.
 * State publication, autoplay, cache hydration and presentation remain owned by each caller.
 */
internal object StreamListEngine {
    private val log = Logger.withTag("StreamListEngine")

    /**
     * How long one provider may take to answer a stream request.
     *
     * The runtime's own ceiling is a minute, which is right for the settings test but wrong here:
     * sixty providers share ten JS slots, so one that is still thinking after ten seconds keeps
     * nine others waiting for an answer the viewer has already given up on.
     */
    internal const val STREAM_PLUGIN_TIMEOUT_MS = 10_000L

    /**
     * How long an add-on's answer may stand in for a new request.
     *
     * Long enough to cover the sheet → player handoff and a return to the same episode, short
     * enough that a signed link inside the payload is still the one the source just minted.
     */
    internal const val STREAM_PAYLOAD_REUSE_WINDOW_MS = 2 * 60 * 1000L

    /**
     * How slow a source's own answers must be before it is treated as one of the backups.
     *
     * Every source is a request per title and the slowest one bounds the sheet, so a host measured
     * this slow is what a backup is for: it still answers when the rest come up short, and it no
     * longer bounds a title the faster sources already cover. The measurement is per source, so a
     * host that speeds up stops being a backup by itself.
     */
    internal const val BACKUP_SOURCE_SLOW_MS = 8_000L

    /**
     * How many playable links the main sources must return before the backups are left alone.
     *
     * Six is a list the viewer can pick from — a couple of qualities from two or three sources;
     * below it the sheet is short enough that the slower sources are worth the wait they cost.
     */
    internal const val BACKUP_SOURCE_MINIMUM_LINKS = 6

    /** Whether this many links is few enough to ask the backup sources as well. */
    internal fun backupSourcesAreNeeded(playableLinks: Int): Boolean =
        playableLinks < BACKUP_SOURCE_MINIMUM_LINKS

    /** Whether a source's own measured answer is slow enough that it belongs behind the backups. */
    internal fun isBackupSourceSpeed(measuredSpeedMs: Long?): Boolean =
        measuredSpeedMs != null && measuredSpeedMs >= BACKUP_SOURCE_SLOW_MS

    /**
     * What a backup source publishes when the main sources were enough to pick from.
     *
     * It is not loading and it carries no error, because neither is true; `unaskedProviders` is what
     * keeps the sheet from reporting it among the sources that answered with nothing.
     */
    private fun heldBackBackupGroup(addon: InstalledStreamAddonTarget): AddonStreamGroup =
        AddonStreamGroup(
            addonName = addon.addonName,
            addonId = addon.addonId,
            streams = emptyList(),
            isLoading = false,
            unaskedProviders = 1,
        )

    internal data class LoadBatch(
        val completions: Channel<StreamLoadCompletion>,
        val taskCount: Int,
    )

    fun startLoading(
        scope: CoroutineScope,
        type: String,
        videoId: String,
        season: Int?,
        episode: Int?,
        forceRefresh: Boolean,
        /**
         * Whether an answer from the last couple of minutes may stand in for the request.
         *
         * The callers own this decision: a manual refresh and an auto-play run both refuse it, so a
         * link chosen without the viewer looking at the list is never one that may have expired.
         */
        reuseFreshPayloads: Boolean,
        streamAddons: List<InstalledStreamAddonTarget>,
        pluginProviderGroups: List<PluginProviderGroup>,
        serverSources: List<ServerStreamSource>,
        measuredSpeeds: Map<String, Long>,
        preferredRanksByAddonId: Map<String, Int?>,
        profileId: Int,
        contentKey: String,
    ): LoadBatch {
        val taskCount = streamAddons.size + pluginProviderGroups.sumOf { it.scrapers.size } + serverSources.size

        /*
         * One slot for every source the batch will answer with.
         *
         * `Channel.BUFFERED` holds sixty-four, and a sheet can carry more sources than that: the
         * providers that are resting answer at once, so a burst fills a smaller buffer while the
         * reader is still publishing the first answers, `trySend` drops the rest, and the reader
         * then waits for a completion that was already thrown away. Sized to the batch, the buffer
         * cannot fill, and every source that was counted is a source that is waited for.
         */
        val completions = Channel<StreamLoadCompletion>(capacity = taskCount.coerceAtLeast(1))

        fun publish(completion: StreamLoadCompletion) {
            if (completions.trySend(completion).isFailure) {
                log.d { "Dropped a stream source completion: the reader is gone" }
            }
        }

        /*
         * The main sources decide whether the backups are worth asking.
         *
         * Every source is a request per title, and the slower ones are what a backup is for: a
         * source measured slow on its own answers already is one, and the rest are backups by the
         * viewer's own marking. Each main source reports how many links it found, and the last one
         * to answer adds them up, so the decision costs no request of its own and a title the main
         * sources cover never pays for a backup.
         */
        val backupAddonIds = streamAddons
            .filter { addon -> isBackupSourceSpeed(measuredSpeeds[addon.manifestUrl]) }
            .mapTo(mutableSetOf()) { addon -> addon.addonId }
        val mainSourceCount = streamAddons.count { addon -> addon.addonId !in backupAddonIds } +
            serverSources.size
        val mainAnswers = Channel<Int>(capacity = mainSourceCount.coerceAtLeast(1))
        val askBackups = CompletableDeferred<Boolean>()
        if (mainSourceCount == 0) {
            // The backups are the only sources there are: holding them back would show nothing.
            askBackups.complete(true)
        } else {
            scope.launch {
                var playableLinks = 0
                repeat(mainSourceCount) { playableLinks += mainAnswers.receive() }
                askBackups.complete(backupSourcesAreNeeded(playableLinks))
            }
        }

        /*
         * An answer that arrived seconds ago stands in for a new request: opening the player's
         * source panel after the sheet, or coming back to the same episode, used to ask every
         * add-on again and wait for the slowest one a second time.
         */
        val reusablePayloads = if (!reuseFreshPayloads || forceRefresh) {
            emptyMap()
        } else {
            StreamResponseCache.freshPayloads(
                profileId = profileId,
                contentKey = contentKey,
                maxAgeMs = STREAM_PAYLOAD_REUSE_WINDOW_MS,
            )
        }

        streamAddons.forEach { addon ->
            val isBackup = addon.addonId in backupAddonIds
            scope.launch {
                // Written from the timed request below, and read after the group is published to
                // name a source that took long enough to bound the sheet.
                var elapsedMs = 0L
                // A payload from the last two minutes is an answer already fetched: showing it costs
                // no request, so holding it back would lose a free link.
                if (isBackup && reusablePayloads[addon.addonId] == null && !askBackups.await()) {
                    // The main sources were enough: this one is held back, not asked, and not lost.
                    publish(StreamLoadCompletion.Addon(heldBackBackupGroup(addon)))
                    return@launch
                }
                val group = runSourceTaskOrFallback(
                    block = {
                val reusedStreams = reusablePayloads[addon.addonId]?.let { payload ->
                    // A payload the parser cannot read is not an error to show: the live request
                    // below still has a chance to answer with something playable.
                    runCatching {
                        StreamParser.parse(
                            payload = payload,
                            addonName = addon.addonName,
                            addonId = addon.addonId,
                            addonLogo = addon.manifest.logoUrl,
                        )
                    }.getOrNull()
                // An answer that held nothing is not worth keeping this source silent for: the
                    // viewer is told "nothing here" by a request that costs a second, not by an
                    // empty group that no later request can fill.
                }?.takeIf { streams -> streams.isNotEmpty() }
                if (reusedStreams != null) {
                    return@runSourceTaskOrFallback AddonStreamGroup(
                        addonName = addon.addonName,
                        addonId = addon.addonId,
                        streams = reusedStreams.expandingPlaylistLinks()
                            .sortedForGroupedDisplay(preferredRanksByAddonId[addon.addonId]),
                        isLoading = false,
                        // No request was made, so the time the source was last measured at stands.
                        speedMs = measuredSpeeds[addon.manifestUrl],
                    )
                }

                val url = buildAddonResourceUrl(
                    manifestUrl = addon.manifest.transportUrl,
                    resource = "stream",
                    type = type,
                    id = videoId,
                )
                log.d { "Fetching streams from ${url.substringAfter("://").substringBefore('/')}" }

                val outcome = streamSourceFetchSemaphore.withPermit {
                    val requestStartedAt = TimeSource.Monotonic.markNow()
                    try {
                        runCatchingUnlessCancelled {
                            val payload = fetchStreamSourcePayload(
                                url = url,
                                forceRefresh = forceRefresh,
                                timeoutMs = streamSourceTimeoutMs(
                                    averageElapsedMs = measuredSpeeds[addon.manifestUrl],
                                ),
                            )
                            StreamResponseCache.save(
                                profileId = profileId,
                                contentKey = contentKey,
                                addonId = addon.addonId,
                                payload = payload,
                            )
                            StreamParser.parse(
                                payload = payload,
                                addonName = addon.addonName,
                                addonId = addon.addonId,
                                addonLogo = addon.manifest.logoUrl,
                            )
                        }
                    } finally {
                        elapsedMs = requestStartedAt.elapsedNow().inWholeMilliseconds
                    }
                }

                if (outcome.isSuccess) {
                    val streams = outcome.getOrNull().orEmpty()
                    AddonSpeedMemory.recordSuccess(
                        profileId = profileId,
                        manifestUrl = addon.manifestUrl,
                        elapsedMs = elapsedMs,
                        resultCount = streams.size,
                    )
                    AddonFailureMemory.recordSuccess(addon.manifestUrl)
                    if (streams.isEmpty()) {
                        AddonSilentSourceMemory.recordEmptyAnswer(profileId, addon.manifestUrl)
                    } else {
                        AddonSilentSourceMemory.recordAnswerWithLinks(profileId, addon.manifestUrl)
                    }
                } else {
                    AddonSpeedMemory.recordFailure(profileId, addon.manifestUrl)
                    AddonFailureMemory.recordFailure(addon.manifestUrl, outcome.exceptionOrNull())
                }

                outcome.fold(
                    onSuccess = { streams ->
                        val expanded = streams.expandingPlaylistLinks()
                        AddonStreamGroup(
                            addonName = addon.addonName,
                            addonId = addon.addonId,
                            streams = expanded.sortedForGroupedDisplay(preferredRanksByAddonId[addon.addonId]),
                            isLoading = false,
                            speedMs = elapsedMs.takeIf { ms -> ms > 0L },
                        )
                    },
                    onFailure = {
                        log.w { "Failed to fetch streams from ${addon.addonName}" }
                        AddonStreamGroup(
                            addonName = addon.addonName,
                            addonId = addon.addonId,
                            streams = emptyList(),
                            isLoading = false,
                            error = getString(Res.string.addon_source_unreachable),
                        )
                    },
                )
                    },
                    fallback = {
                        log.w { "Failed to process streams from ${addon.addonName}" }
                        AddonStreamGroup(
                            addonName = addon.addonName,
                            addonId = addon.addonId,
                            streams = emptyList(),
                            isLoading = false,
                            error = getString(Res.string.addon_source_unreachable),
                        )
                    },
                )
                // A source this slow is the one that bounds the sheet: naming it in the developer
                // log is what says which path is worth working on next, instead of guessing from
                // the list. It is a debug line only — nothing reads it and no screen changes.
                if (elapsedMs >= BACKUP_SOURCE_SLOW_MS) {
                    log.d { "Slow source ${addon.addonName}: ${elapsedMs}ms for $contentKey" }
                }
                publish(StreamLoadCompletion.Addon(group))
                if (!isBackup) {
                    mainAnswers.trySend(group.streams.count { stream -> stream.hasPlayableSource })
                }
            }
        }

        serverSources.forEach { source ->
            scope.launch {
                streamSourceFetchSemaphore.withPermit {
                    val group = source.load()
                    val answered = if (group.error.isNullOrBlank()) {
                        group
                    } else {
                        group.copy(error = getString(Res.string.addon_source_unreachable))
                    }
                    publish(StreamLoadCompletion.Addon(answered))
                    // A media server is a main source: its links count before the backups are asked.
                    mainAnswers.trySend(answered.streams.count { stream -> stream.hasPlayableSource })
                }
            }
        }

        pluginProviderGroups.forEach { providerGroup ->
            providerGroup.scrapers.forEach { scraper ->
                scope.launch {
                    if (PluginScraperHealth.isRested(profileId, scraper.id)) {
                        // Three searches in a row with nothing to show, and this provider sits the
                        // next ten minutes out. It is published as rested so the list does not count
                        // it among the sources that answered with nothing: it was not asked.
                        publish(
                            StreamLoadCompletion.PluginScraper(
                                addonId = providerGroup.addonId,
                                streams = emptyList(),
                                error = null,
                                rested = true,
                            ),
                        )
                        return@launch
                    }
                    val completion = runSourceTaskOrFallback(
                        block = {
                            streamSourceFetchSemaphore.withPermit {
                        val outcome = runCatchingUnlessCancelled {
                            PluginRepository.executeScraper(
                                scraper = scraper,
                                tmdbId = pluginContentId(
                                    videoId = videoId,
                                    season = season,
                                    episode = episode,
                                ),
                                mediaType = type,
                                season = season,
                                episode = episode,
                                // The sheet's budget, not the runtime's one-minute default.
                                timeoutMs = STREAM_PLUGIN_TIMEOUT_MS,
                            ).getOrThrow().map { result ->
                                result.toStreamItem(
                                    scraper = scraper,
                                    addonName = providerGroup.addonName,
                                    addonId = providerGroup.addonId,
                                )
                            }
                        }
                        if (outcome.isSuccess) {
                            PluginScraperHealth.recordSuccess(profileId, scraper.id)
                        } else {
                            PluginScraperHealth.recordFailure(profileId, scraper.id)
                        }
                        outcome.fold(
                            onSuccess = { streams ->
                                StreamLoadCompletion.PluginScraper(
                                    addonId = providerGroup.addonId,
                                    streams = streams,
                                    error = null,
                                )
                            },
                            onFailure = {
                                log.w { "Plugin scraper failed: ${scraper.name}" }
                                StreamLoadCompletion.PluginScraper(
                                    addonId = providerGroup.addonId,
                                    streams = emptyList(),
                                    error = getString(Res.string.streams_failed_to_load_scraper, scraper.name),
                                )
                            },
                        )
                            }
                        },
                        fallback = {
                            log.w { "Plugin scraper failed: ${scraper.name}" }
                            StreamLoadCompletion.PluginScraper(
                                addonId = providerGroup.addonId,
                                streams = emptyList(),
                                error = getString(Res.string.streams_failed_to_load_scraper, scraper.name),
                            )
                        },
                    )
                    publish(completion)
                }
            }
        }

        return LoadBatch(completions = completions, taskCount = taskCount)
    }
}
