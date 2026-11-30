@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.nuvio.app.features.addons

import co.touchlab.kermit.Logger
import kotlinx.atomicfu.locks.SynchronizedObject
import kotlinx.atomicfu.locks.synchronized
import kotlinx.cinterop.CPointerVar
import kotlinx.cinterop.IntVar
import kotlinx.cinterop.UIntVar
import kotlinx.cinterop.addressOf
import kotlinx.cinterop.alloc
import kotlinx.cinterop.allocArray
import kotlinx.cinterop.convert
import kotlinx.cinterop.get
import kotlinx.cinterop.memScoped
import kotlinx.cinterop.pointed
import kotlinx.cinterop.ptr
import kotlinx.cinterop.reinterpret
import kotlinx.cinterop.sizeOf
import kotlinx.cinterop.usePinned
import kotlinx.cinterop.value
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.DelicateCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.newFixedThreadPoolContext
import platform.posix.AF_INET
import platform.posix.AF_UNSPEC
import platform.posix.AI_NUMERICHOST
import platform.posix.IPPROTO_TCP
import platform.posix.POLLIN
import platform.posix.SHUT_WR
import platform.posix.SOCK_STREAM
import platform.posix.SOL_SOCKET
import platform.posix.SO_NOSIGPIPE
import platform.posix.SO_RCVTIMEO
import platform.posix.SO_REUSEADDR
import platform.posix.SO_SNDTIMEO
import platform.posix.TCP_NODELAY
import platform.posix.accept
import platform.posix.addrinfo
import platform.posix.bind
import platform.posix.close
import platform.posix.connect
import platform.posix.freeaddrinfo
import platform.posix.getaddrinfo
import platform.posix.getsockname
import platform.posix.listen
import platform.posix.poll
import platform.posix.pollfd
import platform.posix.recv
import platform.posix.send
import platform.posix.setsockopt
import platform.posix.shutdown
import platform.posix.sockaddr_in
import platform.posix.socket
import platform.posix.timeval

private val tunnelLog = Logger.withTag("AddonPinnedTunnel")

/** The loopback address in the order a socket address stores it: 127.0.0.1, byte-swapped. */
private const val LOOPBACK_ADDRESS = 0x0100007Fu

/** `htons` is a macro on Darwin and is not bound here, so the swap is written out. */
private fun bigEndianShort(value: Int): UShort =
    (((value and 0xFF) shl 8) or ((value shr 8) and 0xFF)).toUShort()

/** The port of a socket address as the host reads it: `sin_port` is stored byte-swapped. */
private fun hostPort(port: UShort): Int =
    ((port.toInt() and 0xFF) shl 8) or ((port.toInt() shr 8) and 0xFF)

/**
 * A loopback proxy that puts the address on the connection itself.
 *
 * Every add-on request is checked against the addresses its name answers with, but the transport
 * resolves the name again when it connects, so a host could answer public while it was inspected and
 * private when the socket opened. Here the app owns the connection: NSURLSession is pointed at this
 * proxy for a TLS request, the proxy reads the `CONNECT host:port` line, resolves the name itself,
 * refuses it unless *every* answer is public, and opens the socket to exactly one of those addresses.
 * The TLS handshake still runs end to end between the session and the server, with the real host name
 * in the handshake and the certificate checked against it, so nothing about the connection's security
 * is re-implemented here — only the address it is made to.
 *
 * A plain `http` request is carried too, because leaving it out would leave a hole rather than escape
 * one: a session configured with an HTTP proxy sends it in absolute form (`GET http://host/path`), so
 * the tunnel reads the same authority from that one line, applies the same rule and rewrites the line
 * into the origin form the server expects. An `https://` URL is still only carried as `CONNECT`.
 *
 * A proxy that cannot listen leaves its port
 * at null and the session keeps the resolver it had; the weaker check is not replaced by a bypass,
 * and the listener is retried on a later request rather than staying dead for the life of the process.
 *
 * One thread carries one tunnel. Both directions are watched by `poll`, which is what lets a finished
 * direction be half-closed while the other one keeps reading: a server that closes its write side is
 * the normal end of every HTTPS exchange, and the client must still be able to read the whole answer.
 * Reading is driven by readiness rather than by a receive timeout, so a connection kept alive in the
 * session's pool is not cut every 30 seconds just because it is quiet.
 *
 * Nothing the caller of [portOrNull] runs opens a socket: the listener is bound on the tunnel's own
 * thread, and no lock is ever held across a system call. A request that arrives before the listener
 * is up answers "not listening" at once and keeps the check it had, and the request after it goes
 * through the tunnel. That is what keeps a bind, a failed bind or an accept from ever parking the
 * thread that asked.
 */
internal object AddonPinnedTunnel {
    /**
     * A port high enough to stay clear of the system services and of the app's own sockets. It is
     * only a preference: the listener binds whatever the system gives it and reports the real port,
     * so a VPN or another proxy already holding this one no longer costs the app its transport.
     */
    private const val PREFERRED_LISTEN_PORT = 48_721
    private const val LISTEN_BACKLOG = 128
    private const val RELAY_BUFFER_BYTES = 16 * 1024
    private const val RELAY_TICK_MS = 1_000
    private const val RELAY_IDLE_TIMEOUT_MS = 300_000L

    /**
     * Last-resort guard for a read that was reported ready and then found nothing: without it such a
     * read would park its thread until the peer spoke. Idleness itself is decided by `poll`, never
     * by this.
     */
    private const val READ_GUARD_SECONDS = 30

    /**
     * Bounds a write that the peer is not draining, and bounds `connect` as well: Darwin's connect
     * waits on the send buffer's timer, so a dead address gives up instead of holding a thread for
     * the whole SYN retry sequence.
     */
    private const val SEND_TIMEOUT_SECONDS = 10

    private const val ACCEPT_RETRY_DELAY_MS = 50L
    private const val ACCEPT_FAILURES_BEFORE_GIVING_UP = 20
    private const val START_RETRY_DELAY_MS = 5_000L

    /**
     * One thread carries one tunnel and one is held in `accept`. The source sheet asks its twelve
     * sources at once and the manifest refresh four more, so this leaves room for that demand and
     * for the next screen that starts before the first one has drained; a sheet that asked before
     * would wait for a thread that never came free.
     */
    private const val TUNNEL_THREADS = 48

    @OptIn(DelicateCoroutinesApi::class)
    private val tunnelDispatcher = newFixedThreadPoolContext(
        name = "addon-pinned-tunnel",
        nThreads = TUNNEL_THREADS,
    )
    private val scope = CoroutineScope(SupervisorJob() + tunnelDispatcher)

    private val lock = SynchronizedObject()
    private var started = false
    private var listener = -1
    private var listenPort = 0
    private var preferredPort = PREFERRED_LISTEN_PORT
    private var nextStartAttemptMs = 0L

    /** Counts start attempts, so an attempt that lost a race or was stopped leaves nothing behind. */
    private var startAttempt = 0

    /** A listener socket and the port it actually bound. */
    private class BoundListener(val fd: Int, val port: Int)

    /**
     * The port the proxy listens on, or null when it is not listening yet.
     *
     * This never opens a socket and never waits for one: the listener is opened on the tunnel's own
     * thread, so a caller is never parked behind a bind, and no lock is held across a system call.
     */
    fun portOrNull(): Int? {
        val port = synchronized(lock) { listenPort }
        if (port > 0) return port

        val attempt = synchronized(lock) {
            if (started || addonTunnelNowMs() < nextStartAttemptMs) return null
            started = true
            startAttempt += 1
            startAttempt
        }
        scope.launch { startListening(attempt) }
        return null
    }

    /**
     * Closes the listener and forgets the ready state, so the next request opens a fresh one on the
     * same preferred port. An accepted tunnel is a socket of its own and finishes on its own.
     */
    fun stop() {
        val openListener = synchronized(lock) {
            val current = listener
            listener = -1
            started = false
            listenPort = 0
            startAttempt += 1
            current
        }
        closeQuietly(openListener)
    }

    /** Opens the listener off the caller's thread; nothing here holds [lock] across a system call. */
    private fun startListening(attempt: Int) {
        try {
            val preferred = synchronized(lock) {
                if (startAttempt != attempt) return
                preferredPort
            }
            val opened = openListener(preferred)
            if (opened == null) {
                synchronized(lock) {
                    if (startAttempt == attempt) {
                        started = false
                        nextStartAttemptMs = addonTunnelNowMs() + START_RETRY_DELAY_MS
                    }
                }
                tunnelLog.w {
                    "Pinned tunnel could not listen; add-on requests keep their resolver for now"
                }
                return
            }

            val accepted = synchronized(lock) {
                if (startAttempt != attempt) {
                    false
                } else {
                    listener = opened.fd
                    listenPort = opened.port
                    // Remembered so a listener that had to be reopened keeps the port the
                    // session's proxy dictionary already points at.
                    preferredPort = opened.port
                    nextStartAttemptMs = 0L
                    true
                }
            }
            if (!accepted) {
                closeQuietly(opened.fd)
                return
            }
            if (preferred != 0 && opened.port != preferred) {
                tunnelLog.w { "Pinned tunnel moved to port ${opened.port}; the session keeps the old one" }
            }
            scope.launch { acceptLoop(opened.fd) }
        } catch (error: Throwable) {
            // A startup failure must leave the app working without the tunnel, never take it down.
            tunnelLog.w { "Pinned tunnel could not start: ${error.message}" }
            synchronized(lock) {
                if (startAttempt == attempt) {
                    started = false
                    nextStartAttemptMs = addonTunnelNowMs() + START_RETRY_DELAY_MS
                }
            }
        }
    }

    private suspend fun acceptLoop(openListener: Int) {
        try {
            var consecutiveFailures = 0
            while (true) {
                if (synchronized(lock) { listener } != openListener) return
                val client = accept(openListener, null, null)
                if (client < 0) {
                    consecutiveFailures += 1
                    if (consecutiveFailures >= ACCEPT_FAILURES_BEFORE_GIVING_UP) {
                        // A listener that keeps failing is closed by the system or left without a
                        // descriptor; keeping its port advertised turns every request into a proxy
                        // error, so the tunnel goes back to "not listening" and reopens on demand.
                        val closed = synchronized(lock) {
                            if (listener != openListener) {
                                false
                            } else {
                                listener = -1
                                started = false
                                listenPort = 0
                                nextStartAttemptMs = addonTunnelNowMs() + START_RETRY_DELAY_MS
                                true
                            }
                        }
                        if (closed) {
                            tunnelLog.w { "Pinned tunnel stopped accepting; it will reopen on demand" }
                            closeQuietly(openListener)
                        }
                        return
                    }
                    delay(ACCEPT_RETRY_DELAY_MS)
                    continue
                }
                consecutiveFailures = 0
                scope.launch { serve(client) }
            }
        } catch (error: Throwable) {
            tunnelLog.w { "Pinned tunnel accept loop stopped: ${error.message}" }
        }
    }

    private fun openListener(preferred: Int): BoundListener? {
        val fd = socket(AF_INET, SOCK_STREAM, 0)
        if (fd < 0) return null
        setSocketInt(fd, SOL_SOCKET, SO_REUSEADDR, 1)

        var bound = bindLoopback(fd, preferred)
        if (!bound && preferred != 0) bound = bindLoopback(fd, 0)
        if (!bound || listen(fd, LISTEN_BACKLOG) != 0) {
            closeQuietly(fd)
            return null
        }
        val port = boundPort(fd)
        if (port <= 0) {
            closeQuietly(fd)
            return null
        }
        return BoundListener(fd, port)
    }

    private fun bindLoopback(fd: Int, port: Int): Boolean = memScoped {
        val address = alloc<sockaddr_in>()
        address.sin_len = sizeOf<sockaddr_in>().convert()
        address.sin_family = AF_INET.convert()
        address.sin_port = bigEndianShort(port)
        address.sin_addr.s_addr = LOOPBACK_ADDRESS
        bind(fd, address.ptr.reinterpret(), sizeOf<sockaddr_in>().convert()) == 0
    }

    private fun boundPort(fd: Int): Int = memScoped {
        val address = alloc<sockaddr_in>()
        val length = alloc<UIntVar>()
        length.value = sizeOf<sockaddr_in>().convert()
        if (getsockname(fd, address.ptr.reinterpret(), length.ptr.reinterpret()) != 0) return@memScoped 0
        hostPort(address.sin_port)
    }

    /** A request head, and whatever the client had already sent after it before the tunnel answered. */
    private class TunnelHead(val text: String, val rest: ByteArray)

    private suspend fun serve(client: Int) {
        var upstream = -1
        try {
            tuneSocket(client)
            val head = readHead(client)
            if (head == null) {
                respond(client, "400 Bad Request")
                return
            }
            // A `CONNECT` line names a tunnel; anything else has to be a plain request in absolute
            // form, and a head that is neither is refused rather than guessed at.
            val connectTarget = parseAddonTunnelTarget(head.text.substringBefore("\r\n"))
            val plain = if (connectTarget == null) parseAddonTunnelPlainRequest(head.text) else null
            val target = connectTarget ?: plain?.target
            if (target == null) {
                respond(client, "400 Bad Request")
                return
            }
            val addresses = chooseAddonTunnelAddresses(resolveHostAddresses(target.host))
            if (addresses.isEmpty()) {
                // The session cannot see the proxy's status line, so the refusal is remembered and
                // the failure it produces is reported as the destination error it really is.
                AddonTunnelRefusals.record(target.host, target.port)
                tunnelLog.w { "Pinned tunnel refused ${target.authority}: no public address" }
                respond(client, "403 Forbidden", markRefusal = plain != null)
                return
            }
            upstream = connectToAny(addresses, target.port)
            if (upstream < 0) {
                tunnelLog.w { "Pinned tunnel could not connect to ${target.authority}" }
                respond(client, "502 Bad Gateway")
                return
            }
            if (plain == null) {
                if (!writeAll(client, CONNECTION_ESTABLISHED)) return
            } else {
                // The head was rewritten into origin form for exactly this socket, and a body the
                // client sent along with it follows.
                if (!writeAll(upstream, plain.head.encodeToByteArray())) return
            }
            if (head.rest.isNotEmpty() && !writeAll(upstream, head.rest)) return
            pump(client, upstream)
        } catch (error: Throwable) {
            tunnelLog.w { "Pinned tunnel failed: ${error.message}" }
        } finally {
            closeQuietly(upstream)
            closeQuietly(client)
        }
    }

    /**
     * Carries both directions of one tunnel on this thread until both are done.
     *
     * `poll` reports which side has something to read, so a quiet tunnel costs no thread time and no
     * receive timeout; the direction that ends is half-closed by shutting the peer's write side, so
     * the other direction can still finish its answer. The tunnel is given up only when nothing has
     * moved for [RELAY_IDLE_TIMEOUT_MS].
     */
    private fun pump(client: Int, upstream: Int) {
        val clientBuffer = ByteArray(RELAY_BUFFER_BYTES)
        val upstreamBuffer = ByteArray(RELAY_BUFFER_BYTES)
        var state = AddonTunnelRelayState.opened(addonTunnelNowMs())
        memScoped {
            val entries = allocArray<pollfd>(2)
            entries[0].fd = client
            entries[1].fd = upstream
            while (!state.isFinished) {
                entries[0].revents = 0
                entries[1].revents = 0
                entries[0].events = if (state.clientReadsOpen) POLLIN.convert() else 0
                entries[1].events = if (state.upstreamReadsOpen) POLLIN.convert() else 0
                val ready = poll(entries, 2.convert(), RELAY_TICK_MS)
                if (ready < 0) return
                val now = addonTunnelNowMs()
                if (ready == 0) {
                    if (state.isIdle(now, RELAY_IDLE_TIMEOUT_MS)) return
                    continue
                }

                // Any reported event means the side has something to say: bytes to relay, or an
                // end of stream, which `recv` reports as zero either way.
                if (state.clientReadsOpen && entries[0].revents.toInt() != 0) {
                    val count = recvInto(client, clientBuffer)
                    if (count > 0) {
                        if (!writeAll(upstream, clientBuffer, count)) return
                        state = state.afterTraffic(now)
                    } else {
                        shutdown(upstream, SHUT_WR)
                        state = state.afterDirectionClosed(AddonTunnelDirection.ClientToUpstream, now)
                    }
                }
                if (state.upstreamReadsOpen && entries[1].revents.toInt() != 0) {
                    val count = recvInto(upstream, upstreamBuffer)
                    if (count > 0) {
                        if (!writeAll(client, upstreamBuffer, count)) return
                        state = state.afterTraffic(now)
                    } else {
                        shutdown(client, SHUT_WR)
                        state = state.afterDirectionClosed(AddonTunnelDirection.UpstreamToClient, now)
                    }
                }
            }
        }
    }

    private fun recvInto(fd: Int, buffer: ByteArray): Int = buffer.usePinned { pinned ->
        recv(fd, pinned.addressOf(0), buffer.size.convert(), 0).toInt()
    }

    /**
     * Reads the request head, or null when the client sent nothing usable.
     *
     * Only the bytes that just arrived are scanned, so a head split across many reads costs one pass
     * over it rather than one pass per read. Bytes that arrived past the head are handed back with it
     * instead of being dropped: a plain request can carry its body in the same read.
     */
    private fun readHead(client: Int): TunnelHead? {
        val buffer = ByteArray(AddonTunnelHeadLimitBytes)
        var total = 0
        while (total < buffer.size) {
            val count = buffer.usePinned { pinned ->
                recv(client, pinned.addressOf(total), (buffer.size - total).convert(), 0).toInt()
            }
            if (count <= 0) return null
            val end = findAddonTunnelHeadEnd(buffer, previousTotal = total, total = total + count)
            total += count
            if (end >= 0) {
                return TunnelHead(
                    text = buffer.decodeToString(0, end),
                    rest = buffer.copyOfRange(end, total),
                )
            }
        }
        return null
    }

    /** Opens a socket to the first address that accepts, so one unreachable answer is not fatal. */
    private fun connectToAny(addresses: List<String>, port: Int): Int {
        for (address in addresses) {
            val fd = connectTo(address, port)
            if (fd >= 0) return fd
        }
        return -1
    }

    private fun connectTo(address: String, port: Int): Int = memScoped {
        val hints = alloc<addrinfo>()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_flags = AI_NUMERICHOST
        val result = alloc<CPointerVar<addrinfo>>()
        if (getaddrinfo(address, port.toString(), hints.ptr, result.ptr) != 0) return@memScoped -1
        val head = result.value ?: return@memScoped -1
        try {
            val entry = head.pointed
            val fd = socket(entry.ai_family, entry.ai_socktype, entry.ai_protocol)
            if (fd < 0) return@memScoped -1
            // Tuned before the connection so the send timeout is what bounds `connect`.
            tuneSocket(fd)
            if (connect(fd, entry.ai_addr, entry.ai_addrlen) != 0) {
                closeQuietly(fd)
                return@memScoped -1
            }
            fd
        } finally {
            freeaddrinfo(head)
        }
    }

    /**
     * Answers a request the tunnel will not carry.
     *
     * [markRefusal] adds [AddonTunnelRefusalHeader] to a plain request's refusal, because that one
     * arrives as a response and its status alone could be the server's own word. A `CONNECT` refusal
     * never reaches the session as a response, so there is nothing for a header to travel on.
     */
    private fun respond(client: Int, status: String, markRefusal: Boolean = false) {
        val head = buildString {
            append("HTTP/1.1 ").append(status).append("\r\n")
            append("Content-Length: 0\r\n")
            if (markRefusal) append(AddonTunnelRefusalHeader).append(": 1\r\n")
            append("\r\n")
        }
        writeAll(client, head.encodeToByteArray())
    }

    private fun writeAll(fd: Int, bytes: ByteArray, count: Int = bytes.size): Boolean {
        var written = 0
        while (written < count) {
            val sent = bytes.usePinned { pinned ->
                send(fd, pinned.addressOf(written), (count - written).convert(), 0).toInt()
            }
            if (sent <= 0) return false
            written += sent
        }
        return true
    }

    /**
     * Sets what a relayed socket needs before anything is sent on it: no Nagle delay for the small
     * TLS and HTTP blocks, no SIGPIPE that would take the process down when a peer disappears, and
     * a bound on both waiting for a write to drain and on waiting for a read after `poll`.
     */
    private fun tuneSocket(fd: Int) {
        setSocketInt(fd, IPPROTO_TCP, TCP_NODELAY, 1)
        setSocketInt(fd, SOL_SOCKET, SO_NOSIGPIPE, 1)
        setSocketTimeout(fd, SO_RCVTIMEO, READ_GUARD_SECONDS)
        setSocketTimeout(fd, SO_SNDTIMEO, SEND_TIMEOUT_SECONDS)
    }

    private fun setSocketInt(fd: Int, level: Int, option: Int, value: Int) {
        memScoped {
            val optionValue = alloc<IntVar>()
            optionValue.value = value
            setsockopt(fd, level, option, optionValue.ptr, sizeOf<IntVar>().convert())
        }
    }

    private fun setSocketTimeout(fd: Int, option: Int, seconds: Int) {
        memScoped {
            val timeout = alloc<timeval>()
            timeout.tv_sec = seconds.convert()
            timeout.tv_usec = 0
            setsockopt(fd, SOL_SOCKET, option, timeout.ptr, sizeOf<timeval>().convert())
        }
    }

    private fun closeQuietly(fd: Int) {
        if (fd >= 0) close(fd)
    }
}

/** The answer that turns the client's socket into the tunnel. */
private val CONNECTION_ESTABLISHED = "HTTP/1.1 200 Connection Established\r\n\r\n".encodeToByteArray()
