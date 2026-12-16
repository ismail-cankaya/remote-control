package io.rcontrol.mobile.agent

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.TrafficStats
import android.os.BatteryManager
import android.os.Build
import android.os.StatFs
import android.os.SystemClock
import io.rcontrol.agent.device.AndroidMapping
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.net.Inet4Address

/**
 * `system.info` (§5.5, Android): bellek, depolama birimleri, ağlar, pil (sıcaklık ve sağlık
 * dahil). `cpu.percent` her zaman `null` (Android 8+ toplam CPU kullanımını vermez). Ağ hızları
 * cihazın toplam trafiğinden, önceki çağrıya göre; varsayılan ağa yazılır.
 */
class SystemProbe(private val ctx: Context, private val storage: StorageRoots) {
    private var lastRx = -1L
    private var lastTx = -1L
    private var lastAt = 0L

    @Synchronized
    fun info(hostname: String, osVersion: String, model: String): JsonObject = buildJsonObject {
        put("hostname", JsonPrimitive(hostname))
        put("osVersion", JsonPrimitive(osVersion))
        put("uptimeSeconds", JsonPrimitive(SystemClock.elapsedRealtime() / 1000))
        put("cpu", buildJsonObject {
            val soc = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Build.SOC_MODEL else ""
            put("model", JsonPrimitive(soc.takeIf { it.isNotBlank() && it != Build.UNKNOWN } ?: ""))
            put("cores", JsonPrimitive(Runtime.getRuntime().availableProcessors()))
            put("percent", JsonNull)
        })
        val mi = ActivityManager.MemoryInfo().also { ctx.getSystemService(ActivityManager::class.java).getMemoryInfo(it) }
        put("memory", buildJsonObject {
            put("totalBytes", JsonPrimitive(mi.totalMem))
            put("usedBytes", JsonPrimitive(mi.totalMem - mi.availMem))
        })
        put("disks", JsonArray(disks()))
        put("network", JsonArray(networks()))
        put("battery", battery() ?: JsonNull)
        put("activeWindow", JsonNull)
        put("model", JsonPrimitive(model))
    }

    private fun disks() = storage.roots().filter { it.kind == "drive" }.mapNotNull { r ->
        val st = runCatching { StatFs(r.path) }.getOrNull() ?: return@mapNotNull null
        buildJsonObject {
            put("mount", JsonPrimitive(r.path))
            put("label", JsonPrimitive(r.label))
            put("totalBytes", JsonPrimitive(st.totalBytes))
            put("freeBytes", JsonPrimitive(st.availableBytes))
        }
    }

    private fun networks(): List<JsonObject> {
        val cm = ctx.getSystemService(ConnectivityManager::class.java)
        val now = SystemClock.elapsedRealtime()
        val rx = TrafficStats.getTotalRxBytes()
        val tx = TrafficStats.getTotalTxBytes()
        val secs = (now - lastAt) / 1000.0
        val (rxRate, txRate) = if (lastRx >= 0 && secs > 0 && rx >= lastRx && tx >= lastTx) {
            ((rx - lastRx) / secs).toLong() to ((tx - lastTx) / secs).toLong()
        } else {
            0L to 0L
        }
        lastRx = rx
        lastTx = tx
        lastAt = now
        val active = cm.activeNetwork
        @Suppress("DEPRECATION") // allNetworks: minSdk 29'da tek liste yolu
        return cm.allNetworks.mapNotNull { n ->
            val lp = cm.getLinkProperties(n) ?: return@mapNotNull null
            val v4 = lp.linkAddresses.map { it.address }.filterIsInstance<Inet4Address>().mapNotNull { it.hostAddress }
            if (v4.isEmpty()) return@mapNotNull null
            val isActive = n == active
            buildJsonObject {
                put("name", JsonPrimitive(lp.interfaceName ?: "?"))
                put("ipv4", JsonArray(v4.map(::JsonPrimitive)))
                put("rxBytesPerSec", JsonPrimitive(if (isActive) rxRate else 0))
                put("txBytesPerSec", JsonPrimitive(if (isActive) txRate else 0))
            }
        }
    }

    private fun battery(): JsonObject? {
        val i = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)) ?: return null
        if (!i.getBooleanExtra(BatteryManager.EXTRA_PRESENT, true)) return null
        val level = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
        if (level < 0 || scale <= 0) return null
        val status = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        return buildJsonObject {
            put("percent", JsonPrimitive(level * 100 / scale))
            put("charging", JsonPrimitive(status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL))
            val t = i.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
            if (t != Int.MIN_VALUE) put("temperatureC", JsonPrimitive(t / 10.0))
            put("health", JsonPrimitive(AndroidMapping.batteryHealth(i.getIntExtra(BatteryManager.EXTRA_HEALTH, 1)) ?: "unknown"))
        }
    }
}
