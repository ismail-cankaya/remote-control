package io.rcontrol.agent.screen

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import java.net.InetAddress

class LocalInterfacesTest {
    private fun iface(
        name: String,
        vararg ips: String,
        up: Boolean = true,
        loopback: Boolean = false,
        pointToPoint: Boolean = false,
    ) = LocalInterface(name, up, loopback, pointToPoint, ips.map(InetAddress::getByName))

    private fun names(all: List<LocalInterface>, vararg listed: String) =
        LocalInterfaces.unlisted(all, listed.toSet()).map { it.name }

    @Test
    fun `erişim noktası arayüzü eklenir`() {
        // Galaxy A34, erişim noktası açık, internet hücresel ağdan.
        val all = listOf(
            iface("lo", "127.0.0.1", loopback = true),
            iface("rmnet0", "10.133.57.3"),
            iface("swlan0", "10.89.175.134"),
        )
        assertEquals(listOf("swlan0"), names(all, "rmnet0"))
    }

    @Test
    fun `sistemin bildirdiği arayüz yinelenmez`() {
        assertEquals(emptyList<String>(), names(listOf(iface("wlan0", "192.168.1.5")), "wlan0"))
    }

    @Test
    fun `şebekenin bildirilmeyen arayüzleri eklenmez`() {
        val all = listOf(iface("rmnet1", "10.2.3.4"), iface("ccmni2", "10.2.3.5"), iface("v4-rmnet0", "192.168.0.4"))
        assertEquals(emptyList<String>(), names(all))
    }

    @Test
    fun `kapalı, noktadan noktaya ve özel IPv4 adresi olmayan arayüzler eklenmez`() {
        val all = listOf(
            iface("swlan0", "10.89.175.134", up = false),
            iface("tun0", "10.8.0.2", pointToPoint = true),
            iface("dummy0", "fe80::1"),
            iface("eth9", "8.8.8.8"),
        )
        assertEquals(emptyList<String>(), names(all))
    }
}
