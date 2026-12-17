package com.nuvio.app.features.p2p

import com.nuvio.app.features.addons.isSafePublicWebUrl

/**
 * The public announce URLs a torrent opened by the app is registered with.
 *
 * A stream usually advertises only a handful of trackers, and some advertise none at all, so a
 * magnet built from it alone reaches a fraction of the peers that already hold the file. The app
 * therefore announces to this list as well: the whole set is tried on every torrent, and a tracker
 * that is down or blocked by the network costs a request, not the stream.
 *
 * The list is shared by both platforms so the peer set no longer depends on which one the app runs
 * on. Entries are kept as written by their operators and de-duplicated, since announce URLs are
 * matched exactly by the engine.
 */
internal object PublicTrackers {
    val All: List<String> = listOf(
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://open.demonii.com:1337/announce",
        "udp://open.stealth.si:80/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://tracker.moeking.me:6969/announce",
        "udp://tracker.openbittorrent.com:6969/announce",
        "udp://tracker.openbittorrent.com:80/announce",
        "udp://explodie.org:6969/announce",
        "udp://opentracker.i2p.rocks:6969/announce",
        "udp://tracker.dler.org:6969/announce",
        "udp://tracker.tiny-vps.com:6969/announce",
        "udp://tracker.qu.ax:6969/announce",
        "udp://tracker.plx.im:6969/announce",
        "udp://tracker.nyaa.vc:6969/announce",
        "udp://tracker.iperson.xyz:6969/announce",
        "udp://tracker.gmi.gd:6969/announce",
        "udp://tracker.fnix.net:6969/announce",
        "udp://tracker.flatuslifir.is:6969/announce",
        "udp://tracker.ducks.party:1984/announce",
        "udp://tracker.bluefrog.pw:2710/announce",
        "udp://tracker.theoks.net:6969/announce",
        "udp://tracker.startwork.cv:1337/announce",
        "udp://tracker.tryhackx.org:6969/announce",
        "udp://udp.tracker.projectk.org:23333/announce",
        "udp://tracker.publictracker.xyz:6969/announce",
        "udp://zer0day.ch:1337/announce",
        "udp://tracker.0x7c0.com:6969/announce",
        "udp://tracker1.bt.moack.co.kr:80/announce",
        "udp://tracker.bittor.pw:1337/announce",
        "udp://tracker.dgweb.moe:6969/announce",
        "udp://tracker.leech.ie:1337/announce",
        "udp://tracker.zhuqiy.com:443/announce",
        "udp://tamas3.ynh.fr:6969/announce",
        "udp://tracker.auctor.tv:6969/announce",
        "http://tracker.renfei.net:8080/announce",
        // HTTP(S) announce endpoints answer in one round trip on a network that throttles UDP,
        // which is what makes the first peer appear within a second on a slow mobile link.
        "https://tracker.tamersunion.org:443/announce",
        "https://tracker.qu.ax:443/announce",
        "https://tracker.dler.org:443/announce",
        "https://opentracker.i2p.rocks:443/announce",
        "https://tracker.gbitt.info:443/announce",
    ).distinct()

    /**
     * The trackers to announce for one torrent.
     *
     * The stream's own `sources` come first: they are the ones its author knows hold the file, and
     * announcing to them is what turns a cold hash into a peer set. The public set follows, so a
     * magnet that names no tracker still reaches peers. A source that lists the same announce URL
     * twice, in either casing, costs one request either way, so it is kept once.
     */
    fun withStreamTrackers(streamTrackers: List<String>): List<String> {
        val seen = mutableSetOf<String>()
        return (streamTrackers + All)
            .map { tracker -> tracker.trim() }
            .filter(::isSafeTorrentTrackerUrl)
            .filter { tracker -> seen.add(tracker.lowercase()) }
    }
}

/** Accepts only public UDP, HTTP or HTTPS announce URLs from an add-on. */
internal fun isSafeTorrentTrackerUrl(value: String): Boolean {
    val tracker = value.trim()
    if (tracker.isEmpty() || tracker.length > 8_192 || '#' in tracker || '\\' in tracker) return false
    if (tracker.any(Char::isISOControl)) return false

    val scheme = tracker.substringBefore("://", "").lowercase()
    if (scheme !in setOf("udp", "http", "https")) return false
    val remainder = tracker.substringAfter("://", "")
    val authority = remainder.substringBeforeAny('/', '?', '#')
    if (authority.isBlank() || authority.any(Char::isWhitespace)) return false

    // Addon URL policy also validates the authority, port and private/special-use IP ranges.
    // The tracker scheme is checked above; HTTPS here is only a host-validation wrapper.
    return isSafePublicWebUrl("https://${remainder.replace(" ", "%20")}")
}

private fun String.substringBeforeAny(vararg delimiters: Char): String {
    val end = indexOfAny(delimiters).takeIf { it >= 0 } ?: length
    return substring(0, end)
}
