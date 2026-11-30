package com.nuvio.app.features.addons

/** A destination read from a tunnel request line, before any address is chosen for it. */
internal data class AddonTunnelTarget(
    val host: String,
    val port: Int,
) {
    /** How the address is written back to the client: an IPv6 literal keeps its brackets. */
    val authority: String
        get() = if (':' in host) "[$host]:$port" else "$host:$port"
}

/** The port a plain `http` request uses when its URL names none. */
private const val AddonTunnelDefaultHttpPort = 80

/**
 * A plain `http` request, read from its absolute form and ready to be forwarded.
 *
 * A session with an HTTP proxy configured sends `GET http://host/path HTTP/1.1` rather than
 * `CONNECT`: the destination is in the request line and the server expects it in origin form. So the
 * tunnel reads the same authority out of the line, checks it by the same rule, and rewrites that one
 * line — the rest of the head and the body are passed through untouched.
 */
internal data class AddonTunnelPlainRequest(
    val target: AddonTunnelTarget,
    /** The head with its request line in origin form, ready to be written to the server. */
    val head: String,
)

/**
 * Reads the destination of a `CONNECT host:port HTTP/1.1` request line.
 *
 * A `CONNECT` always names its port, so a line without one is not a tunnel request.
 */
internal fun parseAddonTunnelTarget(requestLine: String): AddonTunnelTarget? {
    val parts = requestLine.trim().split(' ').filter(String::isNotEmpty)
    if (parts.size < 2 || !parts[0].equals("CONNECT", ignoreCase = true)) return null
    val authority = parts[1]
    if (!authorityIsWellFormed(authority)) return null
    return parseAddonTunnelAuthority(authority, defaultPort = null)
}

/**
 * Reads a plain `http` request head and rewrites its request line into origin form.
 *
 * Only `http://` is accepted here: an `https://` URL reaches a proxy as `CONNECT`, and accepting its
 * absolute form would open an unencrypted socket for a URL that was supposed to be encrypted. A head
 * that is not a request this tunnel carries answers null, and the caller refuses it.
 */
internal fun parseAddonTunnelPlainRequest(head: String): AddonTunnelPlainRequest? {
    val lines = head.split("\r\n")
    val parts = lines.firstOrNull()?.trim()?.split(' ')?.filter(String::isNotEmpty) ?: return null
    if (parts.size != 3) return null

    val method = parts[0]
    if (method.isEmpty() || method.any { it !in 'A'..'Z' && it != '-' }) return null
    val version = parts[2]
    if (!version.equals("HTTP/1.1", ignoreCase = true) && !version.equals("HTTP/1.0", ignoreCase = true)) {
        return null
    }

    val uri = parts[1]
    if (!uri.startsWith("http://", ignoreCase = true)) return null
    val remainder = uri.substring("http://".length)
    if (remainder.isEmpty()) return null
    if (remainder.any { it.isWhitespace() || it.isISOControl() || it == '\\' || it == '@' }) return null

    val authorityEnd = remainder.indexOfFirst { it == '/' || it == '?' || it == '#' }
        .let { index -> if (index < 0) remainder.length else index }
    val authority = remainder.substring(0, authorityEnd)
    if (!authorityIsWellFormed(authority)) return null
    val target = parseAddonTunnelAuthority(authority, defaultPort = AddonTunnelDefaultHttpPort) ?: return null

    // Origin form always begins with a slash: `http://host?x=1` has to reach the server as `/?x=1`.
    val originTarget = remainder.substring(authorityEnd)
    val path = when {
        originTarget.isEmpty() -> "/"
        originTarget.startsWith("/") -> originTarget
        else -> "/$originTarget"
    }
    val rewritten = buildString {
        append(method).append(' ').append(path).append(' ').append(version)
        lines.drop(1).forEach { line -> append("\r\n").append(line) }
    }
    return AddonTunnelPlainRequest(target, rewritten)
}

/** A destination is written as one token: no space, no control byte, no user info, no backslash. */
private fun authorityIsWellFormed(authority: String): Boolean {
    if (authority.isEmpty()) return false
    if (authority.any { it.isWhitespace() || it.isISOControl() }) return false
    if ('\\' in authority) return false
    if ('@' in authority) return false
    return true
}

/**
 * Reads `host[:port]` into a destination, or null when it is not one this tunnel may carry.
 *
 * A literal address is decided here, before a socket exists, exactly like a name whose answer turns
 * out to be private: the tunnel never carries a request to an address that is not public.
 */
private fun parseAddonTunnelAuthority(authority: String, defaultPort: Int?): AddonTunnelTarget? {
    if (!authorityIsWellFormed(authority)) return null

    // A bracketed IPv6 literal ends its host at the bracket, so the port separator is the colon
    // after it — and there is no separator at all when the address is written without a port.
    val portSeparator = if (authority.endsWith("]")) -1 else authority.lastIndexOf(':')
    val rawHost = if (portSeparator > 0) authority.substring(0, portSeparator) else authority
    val port = if (portSeparator > 0) {
        authority.substring(portSeparator + 1)
            .takeIf { text -> text.isNotEmpty() && text.all(Char::isDigit) }
            ?.toIntOrNull()
            ?.takeIf { it in 1..65_535 }
            ?: return null
    } else {
        defaultPort ?: return null
    }

    val host = rawHost.removePrefix("[").removeSuffix("]").trim().lowercase()
    if (host.isEmpty() || '%' in host) return null
    if (':' in host) {
        return if (isPublicNumericAddress(host)) AddonTunnelTarget(host, port) else null
    }
    if (host.none { it == '.' }) return null
    if (host.any { !(it.isLetterOrDigit() || it == '-' || it == '.') }) return null
    if (host.all { it.isDigit() || it == '.' }) {
        return if (isPublicNumericAddress(host)) AddonTunnelTarget(host, port) else null
    }
    return AddonTunnelTarget(host, port)
}

/**
 * Every address the tunnel may try for [addresses], in the order the resolver gave them, and only
 * when all of them are public. The decision is taken at the moment of the connection itself, so
 * nothing can change between the check and the socket.
 *
 * Keeping the whole list is what makes a dual-stack answer work: a host whose first address this
 * network cannot reach used to fail as 502 while NSURLSession on its own would have moved on to the
 * next address. A single non-public answer still refuses the host outright.
 */
internal fun chooseAddonTunnelAddresses(addresses: List<String>): List<String> {
    if (addresses.isEmpty()) return emptyList()
    if (addresses.any { !isPublicNumericAddress(it) }) return emptyList()
    return addresses.distinct()
}

/** The first address [chooseAddonTunnelAddresses] allows, or null when none is usable. */
internal fun chooseAddonTunnelAddress(addresses: List<String>): String? =
    chooseAddonTunnelAddresses(addresses).firstOrNull()
