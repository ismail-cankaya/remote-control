package io.rcontrol.mobile.agent

import android.content.Context
import android.net.wifi.WifiManager
import android.os.PowerManager
import io.rcontrol.agent.transfer.RefCountedActivity

/**
 * Uyanık tutma (ADR-0014, ADR-0024):
 * - CPU: `PARTIAL_WAKE_LOCK` yalnız eşleşmiş bir kumanda bağlıyken veya aktarım sürerken
 *   ([activity] sayacı);
 * - Wi-Fi: düşük gecikmeli kilit ve mDNS için çoklu yayın kilidi servis açık kaldıkça.
 */
class WakeGuard(ctx: Context) {
    private val wake = (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager)
        .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "rcontrol:agent")
        .apply { setReferenceCounted(false) }
    private val wifiManager = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager

    @Suppress("DEPRECATION") // FULL_LOW_LATENCY API 29'dan beri; eski sabit değil
    private val wifi = wifiManager.createWifiLock(WifiManager.WIFI_MODE_FULL_LOW_LATENCY, "rcontrol:agent")
        .apply { setReferenceCounted(false) }
    private val multicast = wifiManager.createMulticastLock("rcontrol:mdns").apply { setReferenceCounted(false) }

    val activity = RefCountedActivity(onFirst = { wake.acquire() }, onLast = { if (wake.isHeld) wake.release() })

    fun onServiceStart() {
        wifi.acquire()
        multicast.acquire()
    }

    fun onServiceStop() {
        if (wifi.isHeld) wifi.release()
        if (multicast.isHeld) multicast.release()
        if (wake.isHeld) wake.release()
    }
}
