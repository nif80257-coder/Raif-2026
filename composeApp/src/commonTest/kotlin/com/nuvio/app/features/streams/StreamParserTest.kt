package com.nuvio.app.features.streams

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

class StreamParserTest {

    @Test
    fun `parse keeps bingeGroup and explicit notWebReady`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://example.com/video.mp4",
                      "name": "1080p",
                      "behaviorHints": {
                        "bingeGroup": "addon-1080p",
                        "notWebReady": true
                      }
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        val stream = streams.single()
        assertEquals("addon-1080p", stream.behaviorHints.bingeGroup)
        assertTrue(stream.behaviorHints.notWebReady)
    }

    @Test
    fun `parse forces notWebReady when proxyHeaders are provided`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://example.com/video.m3u8",
                      "name": "Proxy stream",
                      "behaviorHints": {
                        "proxyHeaders": {
                          "request": {
                            "User-Agent": "Stremio"
                          }
                        }
                      }
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        val stream = streams.single()
        assertTrue(stream.behaviorHints.notWebReady)
        val requestHeaders = stream.behaviorHints.proxyHeaders?.request
        assertNotNull(requestHeaders)
        assertEquals("Stremio", requestHeaders["User-Agent"])
    }

    @Test
    fun `parse keeps notWebReady false when no proxyHeaders and no hint`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://example.com/video.mp4",
                      "name": "Direct"
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        val stream = streams.single()
        assertFalse(stream.behaviorHints.notWebReady)
    }

    @Test
    fun `parse keeps proxy response headers`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://example.com/video.mp4",
                      "behaviorHints": {
                        "proxyHeaders": {
                          "response": {
                            "content-type": "video/mp4",
                            "x-test": "ok"
                          }
                        }
                      }
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        val responseHeaders = streams.single().behaviorHints.proxyHeaders?.response
        assertNotNull(responseHeaders)
        assertEquals("video/mp4", responseHeaders["content-type"])
        assertEquals("ok", responseHeaders["x-test"])
    }

    @Test
    fun `parse keeps client resolve metadata without direct URL`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "name": "Instant",
                      "clientResolve": {
                        "type": "debrid",
                        "infoHash": "abc123",
                        "fileIdx": 4,
                        "sources": ["udp://tracker.example"],
                        "torrentName": "Movie Pack",
                        "filename": "Movie.2024.2160p.mkv",
                        "service": "torbox",
                        "isCached": true,
                        "stream": {
                          "raw": {
                            "size": 1610612736,
                            "indexer": "Indexer",
                            "parsed": {
                              "parsed_title": "Movie",
                              "year": 2024,
                              "resolution": "2160p",
                              "hdr": ["DV"],
                              "audio": ["Atmos"],
                              "episodes": [1, 2],
                              "bit_depth": "10bit"
                            }
                          }
                        }
                      }
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Debrid Fixture",
            addonId = "debrid:torbox",
        )

        val stream = streams.single()
        assertTrue(stream.isDirectDebridStream)
        assertFalse(stream.isTorrentStream)
        assertEquals("abc123", stream.clientResolve?.infoHash)
        assertEquals(4, stream.clientResolve?.fileIdx)
        assertEquals("udp://tracker.example", stream.clientResolve?.sources?.single())
        assertEquals("2160p", stream.clientResolve?.stream?.raw?.parsed?.resolution)
        assertEquals(listOf(1, 2), stream.clientResolve?.stream?.raw?.parsed?.episodes)
    }

    @Test
    fun `parse keeps addon-declared streamType`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://cdn.example.com/playlist?token=abc",
                      "name": "1080p",
                      "type": "hls"
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        assertEquals("hls", streams.single().streamType)
    }

    @Test
    fun `parse normalizes streamType casing and whitespace`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://cdn.example.com/playlist?token=abc",
                      "name": "1080p",
                      "type": " HLS "
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        assertEquals("hls", streams.single().streamType)
    }

    @Test
    fun `normalizeStreamType trims lowercases and blanks to null`() {
        assertEquals("hls", normalizeStreamType(" Hls "))
        assertEquals("dash", normalizeStreamType("DASH"))
        assertEquals(null, normalizeStreamType("   "))
        assertEquals(null, normalizeStreamType(""))
        assertEquals(null, normalizeStreamType(null))
    }

    @Test
    fun `parse leaves streamType null when addon omits it`() {
        val streams = StreamParser.parse(
            payload =
                """
                {
                  "streams": [
                    {
                      "url": "https://example.com/video.mp4",
                      "name": "1080p"
                    }
                  ]
                }
                """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        assertEquals(null, streams.single().streamType)
    }

    @Test
    fun `parse keeps a stream whose only source is ytId`() {
        val stream = StreamParser.parse(
            payload = """{"streams":[{"ytId":"dQw4w9WgXcQ","name":"YouTube"}]}""",
            addonName = "Addon",
            addonId = "addon.id",
        ).single()

        assertEquals("dQw4w9WgXcQ", stream.ytId)
        assertEquals("dQw4w9WgXcQ", stream.youTubeIdToResolve)
        assertEquals("YouTube", stream.name)
        assertEquals(null, stream.url)
        assertTrue(stream.isSelectableForPlayback(debridEnabled = false))
    }

    @Test
    fun `parse trims ytId and drops a blank one`() {
        val streams = StreamParser.parse(
            payload = """{"streams":[{"ytId":"  dQw4w9WgXcQ "},{"ytId":"   "},{"ytId":""}]}""",
            addonName = "Addon",
            addonId = "addon.id",
        )

        assertEquals(listOf("dQw4w9WgXcQ"), streams.map { it.ytId })
    }

    @Test
    fun `parse drops unsafe playback schemes and malformed web authorities`() {
        val streams = StreamParser.parse(
            payload = """
                {"streams":[
                  {"url":"javascript:alert(1)"},
                  {"url":"https://user:password@cdn.example/video.mp4"},
                  {"url":"https://cdn.example:99999/video.mp4"},
                  {"url":"https://cdn.example/video.mp4"},
                  {"url":"magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567"}
                ]}
            """.trimIndent(),
            addonName = "Untrusted",
            addonId = "untrusted.addon",
        )

        assertEquals(2, streams.size)
        assertEquals("https://cdn.example/video.mp4", streams.first().playableDirectUrl)
        assertTrue(streams.last().isTorrentStream)
    }

    @Test
    fun `parse rejects non-web external targets`() {
        val streams = StreamParser.parse(
            payload = """{"streams":[{"externalUrl":"file:///etc/passwd"}]}""",
            addonName = "Untrusted",
            addonId = "untrusted.addon",
        )

        assertTrue(streams.isEmpty())
    }

    @Test
    fun `parse keeps ytId alongside a url without resolving it`() {
        val stream = StreamParser.parse(
            payload = """{"streams":[{"url":"https://example.com/video.mp4","ytId":"dQw4w9WgXcQ"}]}""",
            addonName = "Addon",
            addonId = "addon.id",
        ).single()

        assertEquals("dQw4w9WgXcQ", stream.ytId)
        assertEquals(null, stream.youTubeIdToResolve)
        assertEquals("https://example.com/video.mp4", stream.playableDirectUrl)
    }

    @Test
    fun `parse drops an info hash the p2p engine cannot start`() {
        val streams = StreamParser.parse(
            payload = """
                {"streams":[
                  {"infoHash":"not-a-hash"},
                  {"infoHash":"0123456789abcdef0123456789abcdef01234567"},
                  {"infoHash":"not-a-hash","url":"https://cdn.example/video.mp4"}
                ]}
            """.trimIndent(),
            addonName = "Addon",
            addonId = "addon.id",
        )

        // The row with nothing but a bad hash leaves the list; the row that also has a link stays,
        // playing from that link rather than from a torrent the engine would refuse.
        assertEquals(2, streams.size)
        assertEquals("0123456789abcdef0123456789abcdef01234567", streams.first().infoHash)
        assertEquals("https://cdn.example/video.mp4", streams.last().playableDirectUrl)
        assertEquals(null, streams.last().infoHash)
    }

    @Test
    fun `parse accepts v2 hashes and rejects base32 characters outside its alphabet`() {
        val v2Hash = "ab".repeat(32)
        val streams = StreamParser.parse(
            payload = """{"streams":[{"infoHash":"$v2Hash"},{"infoHash":"${"i".repeat(32)}"}]}""",
            addonName = "Addon",
            addonId = "addon.id",
        )

        assertEquals(listOf(v2Hash), streams.map { it.infoHash })
    }

    @Test
    fun `malformed optional fields do not discard other streams and unsafe trackers are dropped`() {
        val streams = StreamParser.parse(
            payload = """
                {"streams":[
                  {
                    "infoHash":"0123456789abcdef0123456789abcdef01234567",
                    "name":{"unexpected":"object"},
                    "fileIdx":-1,
                    "sources":[{},"tracker:udp://127.0.0.1:6969/announce","tracker:udp://tracker.example.org:6969/announce"]
                  },
                  {"url":"https://cdn.example.org/video.mp4"}
                ]}
            """.trimIndent(),
            addonName = "Untrusted",
            addonId = "addon.id",
        )

        assertEquals(2, streams.size)
        assertEquals(null, streams.first().name)
        assertEquals(null, streams.first().fileIdx)
        assertEquals(listOf("udp://tracker.example.org:6969/announce"), streams.first().p2pTrackers)
        assertEquals("https://cdn.example.org/video.mp4", streams.last().playableDirectUrl)
    }
}
