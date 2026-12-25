package io.rcontrol.agent.screen

import java.net.Inet4Address
import java.net.InetAddress

/** Bir ağ arayüzünün yayın için gereken bilgisi. */
data class LocalInterface(
    val name: String,
    val up: Boolean,
    val loopback: Boolean,
    val pointToPoint: Boolean,
    val addresses: List<InetAddress>,
)

/**
 * Android'in ağ listesinde yer almayan, telefonun kendi kurduğu yerel ağlar (erişim noktası, USB ve
 * Bluetooth paylaşımı). ConnectivityManager bunları bildirmez; WebRTC de bildirilmeyen arayüzü atlar.
 */
object LocalInterfaces {
    // Şebekenin gizli arayüzleri (ör. VoLTE) özel adres taşıyabilir ama yerel ağ değildir.
    private val cellular = Regex("^(v4-)?(rmnet|ccmni|pdp|wwan|seth|clat).*")

    fun unlisted(all: List<LocalInterface>, listed: Set<String>): List<LocalInterface> = all.filter { i ->
        i.up && !i.loopback && !i.pointToPoint && i.name !in listed && !cellular.matches(i.name) &&
            i.addresses.any { it is Inet4Address && it.isSiteLocalAddress }
    }
}
