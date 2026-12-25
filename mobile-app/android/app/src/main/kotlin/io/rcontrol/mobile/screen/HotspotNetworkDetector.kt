package io.rcontrol.mobile.screen

import android.content.Context
import android.util.Log
import io.rcontrol.agent.screen.LocalInterface
import io.rcontrol.agent.screen.LocalInterfaces
import org.webrtc.NetworkChangeDetector
import org.webrtc.NetworkChangeDetector.ConnectionType
import org.webrtc.NetworkChangeDetector.IPAddress
import org.webrtc.NetworkChangeDetector.NetworkInformation
import org.webrtc.NetworkChangeDetector.NetworkSlice
import org.webrtc.NetworkMonitor
import org.webrtc.NetworkMonitorAutoDetect
import java.net.NetworkInterface

/**
 * WebRTC'nin ağ listesine telefonun kendi kurduğu ağları (erişim noktası) ekler. libwebrtc bu
 * listede olmayan arayüzden aday toplamaz: bilgisayar telefonun erişim noktasındayken yayın yalnız
 * hücresel adresi önerir ve kurulamaz.
 */
internal class HotspotNetworkDetector private constructor(
    private val system: NetworkChangeDetector,
) : NetworkChangeDetector by system {
    override fun getActiveNetworkList(): List<NetworkInformation>? {
        // null: sistem listeyi veremiyor; WebRTC o zaman hiçbir arayüzü elemez.
        val listed = system.activeNetworkList ?: return null
        val extra = LocalInterfaces.unlisted(interfaces(), listed.map { it.name }.toSet())
        if (extra.isNotEmpty()) Log.i(TAG, "listeye eklenen yerel ağlar: ${extra.map { it.name }}")
        return listed + extra.map { i ->
            NetworkInformation(
                i.name,
                ConnectionType.CONNECTION_WIFI,
                ConnectionType.CONNECTION_NONE,
                NO_HANDLE,
                i.addresses.map { IPAddress(it.address) }.toTypedArray(),
                NetworkSlice.NO_SLICE,
            )
        }
    }

    private fun interfaces(): List<LocalInterface> = runCatching {
        NetworkInterface.getNetworkInterfaces()?.toList().orEmpty().mapNotNull { n ->
            // Arayüz bu arada kapanabilir.
            runCatching {
                LocalInterface(n.name, n.isUp, n.isLoopback, n.isPointToPoint, n.inetAddresses.toList())
            }.getOrNull()
        }
    }.getOrDefault(emptyList())

    companion object {
        private const val TAG = "HotspotNetworks"

        /** Android'in ağ nesnesi yok: WebRTC soketi ağa değil adrese bağlar (Wi-Fi Direct'te de böyle). */
        private const val NO_HANDLE = 0L

        private var installed = false

        /** Süreçte bir kez, ilk WebRTC bağlantısından önce; flutter_webrtc ile ajan aynı izleyiciyi kullanır. */
        @Synchronized
        fun install() {
            if (installed) return
            NetworkMonitor.getInstance().setNetworkChangeDetectorFactory { observer, context: Context ->
                HotspotNetworkDetector(NetworkMonitorAutoDetect(observer, context))
            }
            installed = true
        }
    }
}
