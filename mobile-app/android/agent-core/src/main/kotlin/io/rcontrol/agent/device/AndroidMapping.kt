package io.rcontrol.agent.device

import kotlin.math.roundToInt

/**
 * Android değerlerinin protokol karşılıkları (saf; JVM'de test edilir). Ses: cihaz adımları
 * (0..max) ↔ 0–100. Yüzde 0 yalnız 0. adımdan, 100 yalnız en üst adımdan gelir; tersi de öyle
 * (1–99 arası yüzde hiçbir zaman sessize veya en üst adıma çevrilmez).
 */
object AndroidMapping {
    fun toPercent(v: Int, max: Int): Int = when {
        max <= 0 || v <= 0 -> 0
        v >= max -> 100
        else -> (v * 100.0 / max).roundToInt().coerceIn(1, 99)
    }

    fun fromPercent(p: Int, max: Int): Int = when {
        max <= 0 || p <= 0 -> 0
        p >= 100 || max == 1 -> max
        else -> (p * max / 100.0).roundToInt().coerceIn(1, max - 1)
    }

    /** `AudioManager.RINGER_MODE_*`: SILENT 0, VIBRATE 1, NORMAL 2. */
    fun ringerFrom(mode: Int): RingerMode = when (mode) {
        0 -> RingerMode.SILENT
        1 -> RingerMode.VIBRATE
        else -> RingerMode.NORMAL
    }

    fun ringerTo(m: RingerMode): Int = when (m) {
        RingerMode.SILENT -> 0
        RingerMode.VIBRATE -> 1
        RingerMode.NORMAL -> 2
    }

    /** `BatteryManager.BATTERY_HEALTH_*` → §5.5 `health`; tanınmayan değer → null. */
    fun batteryHealth(h: Int): String? = when (h) {
        1, 6 -> "unknown"
        2 -> "good"
        3 -> "overheat"
        4 -> "dead"
        5 -> "over_voltage"
        7 -> "cold"
        else -> null
    }

    /** `getExternalFilesDirs` yolundan birimin kökü (`<kök>/Android/data/<paket>/files`); değilse null. */
    fun volumeRoot(appFilesDir: String, pkg: String): String? {
        val marker = "/Android/data/$pkg/"
        val i = appFilesDir.indexOf(marker)
        return if (i > 0) appFilesDir.substring(0, i) else null
    }

    /** Uygulamanın kendi klasörleri (§5.8 Android yol kuralları): iç veri ve her birimde data/obb. */
    fun forbiddenDirs(pkg: String, dataDir: String, volumeRoots: List<String>): List<String> =
        (listOf("/data/data/$pkg", dataDir) +
            volumeRoots.flatMap { listOf("$it/Android/data/$pkg", "$it/Android/obb/$pkg") }).distinct()
}
