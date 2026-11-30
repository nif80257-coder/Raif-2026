package com.nuvio.app.features.addons

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class AddonTunnelRulesTest {
    @Test
    fun `a connect line names the host and port the tunnel may reach`() {
        val target = parseAddonTunnelTarget("CONNECT addons.example.org:443 HTTP/1.1")

        assertEquals("addons.example.org", target?.host)
        assertEquals(443, target?.port)
        assertEquals("addons.example.org:443", target?.authority)
    }

    @Test
    fun `only a connect line is accepted`() {
        assertNull(parseAddonTunnelTarget("GET /manifest.json HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("POST http://addons.example.org/manifest.json HTTP/1.1"))
        assertNull(parseAddonTunnelTarget(""))
    }

    @Test
    fun `a malformed destination is refused`() {
        assertNull(parseAddonTunnelTarget("CONNECT addons.example.org HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("CONNECT addons.example.org: HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("CONNECT addons.example.org:0 HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("CONNECT addons.example.org:70000 HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("CONNECT user@addons.example.org:443 HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("CONNECT single-label:443 HTTP/1.1"))
    }

    @Test
    fun `a literal private address is refused before the tunnel opens a socket`() {
        assertNull(parseAddonTunnelTarget("CONNECT 127.0.0.1:443 HTTP/1.1"))
        assertNull(parseAddonTunnelTarget("CONNECT 192.168.1.20:443 HTTP/1.1"))
        assertEquals(443, parseAddonTunnelTarget("CONNECT 93.184.216.34:443 HTTP/1.1")?.port)
    }

    @Test
    fun `the tunnel connects to the first public answer and refuses a mixed one`() {
        assertEquals("93.184.216.34", chooseAddonTunnelAddress(listOf("93.184.216.34")))
        assertEquals(
            "93.184.216.34",
            chooseAddonTunnelAddress(listOf("93.184.216.34", "2606:2800:220:1::1")),
        )
        assertNull(chooseAddonTunnelAddress(listOf("93.184.216.34", "10.1.2.3")))
        assertNull(chooseAddonTunnelAddress(listOf("127.0.0.1")))
        assertNull(chooseAddonTunnelAddress(emptyList()))
    }

    @Test
    fun `every public answer is kept in the order the resolver gave it`() {
        assertEquals(
            listOf("93.184.216.34", "2606:2800:220:1::1"),
            chooseAddonTunnelAddresses(listOf("93.184.216.34", "2606:2800:220:1::1")),
        )
    }

    @Test
    fun `a repeated answer is kept once`() {
        assertEquals(
            listOf("93.184.216.34"),
            chooseAddonTunnelAddresses(listOf("93.184.216.34", "93.184.216.34")),
        )
    }

    @Test
    fun `one private answer refuses the whole list`() {
        assertTrue(
            chooseAddonTunnelAddresses(listOf("93.184.216.34", "192.168.1.20")).isEmpty(),
        )
        assertTrue(chooseAddonTunnelAddresses(emptyList()).isEmpty())
    }

    @Test
    fun `a plain request is rewritten from absolute form`() {
        val head = "GET http://addons.example.org/manifest.json HTTP/1.1\r\n" +
            "Host: addons.example.org\r\n\r\n"

        val plain = parseAddonTunnelPlainRequest(head)

        assertEquals("addons.example.org", plain?.target?.host)
        assertEquals(80, plain?.target?.port)
        assertEquals(
            "GET /manifest.json HTTP/1.1\r\nHost: addons.example.org\r\n\r\n",
            plain?.head,
        )
    }

    @Test
    fun `a plain request keeps the port it names and its query`() {
        val plain = parseAddonTunnelPlainRequest(
            "GET http://addons.example.org:8080/m?a=1 HTTP/1.1\r\nHost: addons.example.org:8080\r\n\r\n",
        )

        assertEquals(8080, plain?.target?.port)
        assertTrue(plain?.head?.startsWith("GET /m?a=1 HTTP/1.1\r\n") == true)
    }

    @Test
    fun `a plain request that names no path seeks the root`() {
        val bare = parseAddonTunnelPlainRequest(
            "GET http://addons.example.org HTTP/1.1\r\nHost: addons.example.org\r\n\r\n",
        )
        assertEquals("GET / HTTP/1.1\r\nHost: addons.example.org\r\n\r\n", bare?.head)

        val query = parseAddonTunnelPlainRequest(
            "GET http://addons.example.org?x=1 HTTP/1.1\r\nHost: addons.example.org\r\n\r\n",
        )
        assertTrue(query?.head?.startsWith("GET /?x=1 HTTP/1.1") == true)
    }

    @Test
    fun `a secure or tunnelled destination is never read as a plain request`() {
        assertNull(
            parseAddonTunnelPlainRequest(
                "GET https://addons.example.org/manifest.json HTTP/1.1\r\nHost: addons.example.org\r\n\r\n",
            ),
        )
        assertNull(
            parseAddonTunnelPlainRequest(
                "GET /manifest.json HTTP/1.1\r\nHost: addons.example.org\r\n\r\n",
            ),
        )
        assertNull(parseAddonTunnelPlainRequest("GET ftp://addons.example.org/x HTTP/1.1\r\n\r\n"))
        assertNull(parseAddonTunnelPlainRequest("CONNECT addons.example.org:443 HTTP/1.1\r\n\r\n"))
    }

    @Test
    fun `a plain request to a private or malformed destination is refused`() {
        assertNull(
            parseAddonTunnelPlainRequest("GET http://127.0.0.1:8080/x HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n"),
        )
        assertNull(
            parseAddonTunnelPlainRequest("GET http://user:pw@addons.example.org/x HTTP/1.1\r\n\r\n"),
        )
        assertNull(parseAddonTunnelPlainRequest("GET http://single-label/x HTTP/1.1\r\n\r\n"))
        assertNull(parseAddonTunnelPlainRequest("GET http://addons.example.org:0/x HTTP/1.1\r\n\r\n"))
    }

    @Test
    fun `a plain request keeps every header line it was given`() {
        val head = "POST http://addons.example.org/hook HTTP/1.1\r\nHost: addons.example.org\r\n" +
            "Content-Length: 2\r\nContent-Type: text/plain\r\n\r\n"

        val plain = parseAddonTunnelPlainRequest(head)

        assertEquals(
            "POST /hook HTTP/1.1\r\nHost: addons.example.org\r\nContent-Length: 2\r\n" +
                "Content-Type: text/plain\r\n\r\n",
            plain?.head,
        )
    }
}
