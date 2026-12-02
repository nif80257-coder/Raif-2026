@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.cinemax.app.p2p

import cnames.structs.nuvio_engine
import com.cinemax.app.p2p.native.NUVIO_ENGINE_EVENT_STREAM_PREPARED
import com.cinemax.app.p2p.native.NUVIO_ENGINE_EVENT_STREAM_STOPPED
import com.cinemax.app.p2p.native.NUVIO_ENGINE_EVENT_TORRENT_ERROR
import com.cinemax.app.p2p.native.NUVIO_ENGINE_EVENT_TORRENT_METADATA_READY
import com.cinemax.app.p2p.native.NUVIO_ENGINE_STATUS_NO_EVENT
import com.cinemax.app.p2p.native.NUVIO_ENGINE_STATUS_OK
import com.cinemax.app.p2p.native.NUVIO_ENGINE_TORRENT_PROFILE_BALANCED
import com.cinemax.app.p2p.native.NUVIO_ENGINE_UPLOAD_DISABLED
import com.cinemax.app.p2p.native.nuvio_engine_add_torrent
import com.cinemax.app.p2p.native.nuvio_engine_config
import com.cinemax.app.p2p.native.nuvio_engine_config_init_sized
import com.cinemax.app.p2p.native.nuvio_engine_create
import com.cinemax.app.p2p.native.nuvio_engine_event
import com.cinemax.app.p2p.native.nuvio_engine_event_init_sized
import com.cinemax.app.p2p.native.nuvio_engine_poll_event
import com.cinemax.app.p2p.native.nuvio_engine_prepare_stream
import com.cinemax.app.p2p.native.nuvio_engine_status_message
import com.cinemax.app.p2p.native.nuvio_engine_stop_stream
import com.cinemax.app.p2p.native.nuvio_engine_stream_request
import com.cinemax.app.p2p.native.nuvio_engine_stream_request_init_sized
import com.cinemax.app.p2p.native.nuvio_engine_torrent_request
import com.cinemax.app.p2p.native.nuvio_engine_torrent_request_init_sized
import kotlinx.cinterop.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.datetime.Clock
import platform.Foundation.NSFileManager
import platform.Foundation.NSHomeDirectory

/** How much of a torrent stays on disk between plays, so a second episode starts warm. */
private const val DISK_CACHE_BYTES = 2L * 1024L * 1024L * 1024L

/** Recent pieces are read from memory, which is what keeps a big file from stalling. */
private const val MEMORY_CACHE_BYTES = 128L * 1024L * 1024L

/** How long a request may wait for its answer before the row says it failed. */
private const val REQUEST_TIMEOUT_MS = 90_000L

/**
 * Trackers every magnet carries. A magnet with no tracker waits for a DHT lookup
 * that can take a minute on a phone connection; these answer in seconds, and the
 * engine adds the peers it learns to the same swarm. The HTTP ones matter on a
 * mobile network that drops UDP announces, which is most of them.
 */
private val PUBLIC_TRACKERS = listOf(
    "udp://tracker.opentrackr.org:1337/announce",
    "udp://open.demonii.com:1337/announce",
    "udp://tracker.openbittorrent.com:6969/announce",
    "udp://exodus.desync.com:6969/announce",
    "udp://tracker.torrent.eu.org:451/announce",
    "http://bt1.archive.org:6969/announce",
    "http://bt2.archive.org:6969/announce",
    "https://tracker.tamersunion.org:443/announce"
)

/** How long a stop may wait before the next torrent is prepared over it. */
private const val STOP_TIMEOUT_MS = 5_000L

/** A torrent that cannot be prepared, with the reason the sheet shows. */
class TorrentEngineError(message: String) : Exception(message)

/**
 * The torrent engine, served from this device.
 *
 * A source that answers with a hash and no file is not playable as it stands: the
 * engine joins the swarm, checks the pieces it needs, and answers with a link on
 * `127.0.0.1` that the player opens like any other. Nothing is uploaded — the
 * engine runs with uploads off — and the pieces that were read stay in the cache
 * so a second episode of the same torrent does not start from nothing.
 *
 * The engine itself outlives a single stream: it keeps the torrent warm for five
 * minutes after the player closes, which is what makes "next episode" quick.
 */
object TorrentEngine {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val mutex = Mutex()
    private var engine: CPointer<nuvio_engine>? = null
    private var streamId: String? = null
    private val addedTorrents = mutableSetOf<String>()

    /**
     * Starts the engine and its peer discovery at launch, so the first torrent a
     * viewer taps does not pay for both: a cold engine bootstraps the DHT when the
     * magnet arrives, and that bootstrap is most of the wait the sheet showed.
     */
    fun prepare() {
        scope.launch {
            withContext(Dispatchers.Default) {
                mutex.withLock { runCatching { ensureEngine() } }
            }
        }
    }

    /**
     * Prepares one file inside a torrent and answers with the local link to play.
     * It returns only once the engine reports the stream ready, because a magnet
     * on its own has nothing to play yet.
     */
    suspend fun streamURL(infoHash: String, fileIdx: Int?, filename: String?): String =
        withContext(Dispatchers.Default) {
            mutex.withLock {
                stopLocked()
                val hash = infoHash.trim().lowercase()
                if (hash.isEmpty()) throw TorrentEngineError("المصدر لا يحمل بصمة تورنت")
                val active = ensureEngine()
                val torrentId = if (addedTorrents.contains(hash)) {
                    hash
                } else {
                    addTorrent(active, magnetFor(hash, filename)).also { addedTorrents += hash }
                }
                val prepared = prepareStream(active, torrentId, fileIdx, filename)
                streamId = prepared.first
                prepared.second
            }
        }

    /** Stops the prepared file; the engine and its warm torrent stay for the next one. */
    suspend fun stop() {
        withContext(Dispatchers.Default) { mutex.withLock { stopLocked() } }
    }

    private suspend fun stopLocked() {
        val active = engine ?: return
        val id = streamId ?: return
        streamId = null
        // A stop the engine does not answer must not hold the next torrent for the
        // whole request budget: the command is fire-and-forget, so it is given a
        // few seconds of its own and its answer is not required.
        runCatching {
            val requestId = memScoped {
                val output = alloc<ULongVar>()
                checkStatus(nuvio_engine_stop_stream(active, id, output.ptr))
                output.value
            }
            awaitEvent(active, requestId, NUVIO_ENGINE_EVENT_STREAM_STOPPED, STOP_TIMEOUT_MS)
        }
    }

    private fun ensureEngine(): CPointer<nuvio_engine> {
        engine?.let { return it }
        val stateDirectory = NSHomeDirectory() + "/Library/Application Support/CINEMAXEngine/state"
        val cacheDirectory = NSHomeDirectory() + "/Library/Caches/CINEMAXEngine"
        createDirectory(stateDirectory)
        createDirectory(cacheDirectory)
        val created = memScoped {
            val config = alloc<nuvio_engine_config>()
            nuvio_engine_config_init_sized(config.ptr, sizeOf<nuvio_engine_config>().toUInt())
            config.data_directory = stateDirectory.cstr.getPointer(this)
            config.cache_directory = cacheDirectory.cstr.getPointer(this)
            config.memory_cache_capacity_bytes = MEMORY_CACHE_BYTES.toULong()
            config.disk_cache_capacity_bytes = DISK_CACHE_BYTES.toULong()
            // A phone on a metered connection uploads nothing: this app plays the
            // swarm, it does not feed it.
            config.upload_mode = NUVIO_ENGINE_UPLOAD_DISABLED
            config.upload_limit_bytes_per_second = 0uL
            config.stream_inactivity_timeout_milliseconds = 0u
            // Five minutes warm, so the next episode of a series starts from a
            // connected peer set instead of bootstrapping again.
            config.warm_torrent_timeout_milliseconds = 300_000u
            config.tls_ca_bundle_path = null
            config.torrent_profile = NUVIO_ENGINE_TORRENT_PROFILE_BALANCED
            val output = alloc<CPointerVar<nuvio_engine>>()
            checkStatus(nuvio_engine_create(config.ptr, output.ptr))
            output.value ?: throw TorrentEngineError("تعذر بدء محرّك التورنت")
        }
        engine = created
        return created
    }

    private suspend fun addTorrent(active: CPointer<nuvio_engine>, magnet: String): String {
        val requestId = memScoped {
            val request = alloc<nuvio_engine_torrent_request>()
            nuvio_engine_torrent_request_init_sized(
                request.ptr,
                sizeOf<nuvio_engine_torrent_request>().toUInt()
            )
            request.magnet_uri = magnet.cstr.getPointer(this)
            request.source_type = 0u
            val output = alloc<ULongVar>()
            checkStatus(nuvio_engine_add_torrent(active, request.ptr, output.ptr))
            output.value
        }
        return awaitEvent(active, requestId, NUVIO_ENGINE_EVENT_TORRENT_METADATA_READY).torrentId
            ?: throw TorrentEngineError("لم يصل تعريف التورنت")
    }

    private suspend fun prepareStream(
        active: CPointer<nuvio_engine>,
        torrentId: String,
        fileIndex: Int?,
        filename: String?
    ): Pair<String, String> {
        val requestId = memScoped {
            val request = alloc<nuvio_engine_stream_request>()
            nuvio_engine_stream_request_init_sized(
                request.ptr,
                sizeOf<nuvio_engine_stream_request>().toUInt()
            )
            request.torrent_id = torrentId.cstr.getPointer(this)
            // The engine reads this as "the largest file", which is what a film is.
            request.file_index = fileIndex?.toUInt() ?: UInt.MAX_VALUE
            request.filename_hint = filename?.cstr?.getPointer(this)
            val output = alloc<ULongVar>()
            checkStatus(nuvio_engine_prepare_stream(active, request.ptr, output.ptr))
            output.value
        }
        val event = awaitEvent(active, requestId, NUVIO_ENGINE_EVENT_STREAM_PREPARED)
        val id = event.streamId ?: throw TorrentEngineError("لم يصل رابط التورنت")
        val url = event.streamUrl ?: throw TorrentEngineError("لم يصل رابط التورنت")
        return id to url
    }

    private class NativeEvent(
        val type: UInt,
        val requestId: ULong,
        val torrentId: String?,
        val message: String?,
        val streamId: String?,
        val streamUrl: String?
    )

    /**
     * Waits for the answer that belongs to one request. An error event carrying the
     * same request ends the wait with its message, and a request that never answers
     * fails instead of leaving the row spinning for ever.
     */
    private suspend fun awaitEvent(
        active: CPointer<nuvio_engine>,
        requestId: ULong,
        expectedType: UInt,
        timeoutMs: Long = REQUEST_TIMEOUT_MS
    ): NativeEvent {
        val deadline = Clock.System.now().toEpochMilliseconds() + timeoutMs
        while (true) {
            currentCoroutineContext().ensureActive()
            if (Clock.System.now().toEpochMilliseconds() > deadline) {
                throw TorrentEngineError("لم يستجب التورنت في الوقت المتوقع")
            }
            val event = pollEvent(active) ?: run {
                delay(20L)
                null
            } ?: continue
            if (event.requestId == requestId && event.type == NUVIO_ENGINE_EVENT_TORRENT_ERROR) {
                throw TorrentEngineError(event.message ?: "تعذر تجهيز التورنت")
            }
            if (event.requestId == requestId && event.type == expectedType) return event
        }
    }

    private fun pollEvent(active: CPointer<nuvio_engine>): NativeEvent? = memScoped {
        val event = alloc<nuvio_engine_event>()
        nuvio_engine_event_init_sized(event.ptr, sizeOf<nuvio_engine_event>().toUInt())
        val status = nuvio_engine_poll_event(active, event.ptr)
        if (status == NUVIO_ENGINE_STATUS_NO_EVENT) return@memScoped null
        checkStatus(status)
        NativeEvent(
            type = event.type,
            requestId = event.request_id,
            torrentId = event.torrent_id.toKString().ifBlank { null },
            message = event.message.toKString().ifBlank { null },
            streamId = event.stream_id.toKString().ifBlank { null },
            streamUrl = event.stream_url.toKString().ifBlank { null }
        )
    }

    private fun checkStatus(status: UInt) {
        if (status == NUVIO_ENGINE_STATUS_OK) return
        val message = nuvio_engine_status_message(status)?.toKString()
        throw TorrentEngineError(message ?: "خطأ في محرّك التورنت ($status)")
    }

    private fun CreateDirectory(path: String) = path

    private fun createDirectory(path: String) {
        NSFileManager.defaultManager.createDirectoryAtPath(
            path,
            withIntermediateDirectories = true,
            attributes = null,
            error = null
        )
    }

    private fun magnetFor(hash: String, filename: String?): String = buildString {
        append("magnet:?xt=urn:btih:").append(hash)
        if (!filename.isNullOrBlank()) append("&dn=").append(filename)
        PUBLIC_TRACKERS.forEach { tracker -> append("&tr=").append(tracker) }
    }

    @Suppress("unused")
    private fun guardedCancellation(error: Throwable) {
        if (error is CancellationException) throw error
    }
}
