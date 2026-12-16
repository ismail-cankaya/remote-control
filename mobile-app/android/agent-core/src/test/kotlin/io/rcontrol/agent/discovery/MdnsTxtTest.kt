package io.rcontrol.agent.discovery

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class MdnsTxtTest {
    @Test
    fun `txt record matches go agent with android platform`() {
        val fp = "ab".repeat(32)
        assertEquals(
            listOf("v" to "1", "id" to "id-1", "name" to "Çalışma Telefonu", "platform" to "android", "fp" to fp),
            MdnsTxt.record("id-1", "Çalışma Telefonu", fp),
        )
        assertEquals("_rcontrol._tcp", MdnsTxt.SERVICE_TYPE)
    }

    @Test
    fun `long turkish name clipped on utf8 boundary`() {
        val name = "ş".repeat(200) // 400 bayt
        val (k, v) = MdnsTxt.record("x", name, "f").first { it.first == "name" }
        val bytes = "$k=$v".toByteArray(Charsets.UTF_8).size
        assertTrue(bytes <= 255, "$bytes bayt")
        assertTrue(v.all { it == 'ş' })
        assertEquals(125, v.length) // "name=" 5 + 125×2 = 255
    }

    @Test
    fun `instance name clipped to dns label`() {
        val n = MdnsTxt.instanceName("ğ".repeat(40))
        assertTrue(n.toByteArray(Charsets.UTF_8).size <= 63)
        assertEquals(31, n.length)
    }
}
