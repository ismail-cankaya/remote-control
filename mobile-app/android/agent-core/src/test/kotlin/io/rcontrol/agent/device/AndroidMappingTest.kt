package io.rcontrol.agent.device

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test

class AndroidMappingTest {
    @Test
    fun `toPercent rounds 1 of 15 to 7`() {
        assertEquals(7, AndroidMapping.toPercent(1, 15))
        assertEquals(0, AndroidMapping.toPercent(0, 15))
        assertEquals(100, AndroidMapping.toPercent(15, 15))
        // 0 yalnız 0'dan, 100 yalnız max'tan: 1/200 → 1, 199/200 → 99
        assertEquals(1, AndroidMapping.toPercent(1, 200))
        assertEquals(99, AndroidMapping.toPercent(199, 200))
        assertEquals(0, AndroidMapping.toPercent(3, 0)) // max 0 (ses akışı yok)
    }

    @Test
    fun `fromPercent(1, 15) == 1`() {
        assertEquals(1, AndroidMapping.fromPercent(1, 15))
        assertEquals(14, AndroidMapping.fromPercent(99, 15)) // 100 olmayan yüzde en üst adıma çıkmaz
        assertEquals(8, AndroidMapping.fromPercent(50, 15))
    }

    @Test
    fun `fromPercent(0) == 0`() {
        assertEquals(0, AndroidMapping.fromPercent(0, 15))
        assertEquals(0, AndroidMapping.fromPercent(0, 7))
    }

    @Test
    fun `fromPercent(100, 15) == 15`() {
        assertEquals(15, AndroidMapping.fromPercent(100, 15))
        assertEquals(1, AndroidMapping.fromPercent(100, 1))
        assertEquals(1, AndroidMapping.fromPercent(40, 1))
    }

    @Test
    fun `round trip lands on the same step`() {
        for (max in listOf(1, 7, 15, 25, 100)) { // max ≤ 100: her adımın ayrı yüzdesi var
            for (v in 0..max) assertEquals(v, AndroidMapping.fromPercent(AndroidMapping.toPercent(v, max), max), "v=$v max=$max")
        }
    }

    @Test
    fun `ringer mapping all three`() {
        // AudioManager.RINGER_MODE_SILENT = 0, VIBRATE = 1, NORMAL = 2
        assertEquals(RingerMode.SILENT, AndroidMapping.ringerFrom(0))
        assertEquals(RingerMode.VIBRATE, AndroidMapping.ringerFrom(1))
        assertEquals(RingerMode.NORMAL, AndroidMapping.ringerFrom(2))
        assertEquals(0, AndroidMapping.ringerTo(RingerMode.SILENT))
        assertEquals(1, AndroidMapping.ringerTo(RingerMode.VIBRATE))
        assertEquals(2, AndroidMapping.ringerTo(RingerMode.NORMAL))
    }

    @Test
    fun `unknown battery health → null`() {
        // BatteryManager.BATTERY_HEALTH_*: UNKNOWN 1, GOOD 2, OVERHEAT 3, DEAD 4, OVER_VOLTAGE 5, UNSPECIFIED_FAILURE 6, COLD 7
        assertEquals("good", AndroidMapping.batteryHealth(2))
        assertEquals("overheat", AndroidMapping.batteryHealth(3))
        assertEquals("dead", AndroidMapping.batteryHealth(4))
        assertEquals("over_voltage", AndroidMapping.batteryHealth(5))
        assertEquals("cold", AndroidMapping.batteryHealth(7))
        assertEquals("unknown", AndroidMapping.batteryHealth(1))
        assertEquals("unknown", AndroidMapping.batteryHealth(6))
        assertNull(AndroidMapping.batteryHealth(99))
    }

    @Test
    fun `volume root from app external files dir`() {
        val pkg = "io.rcontrol.mobile"
        assertEquals("/storage/emulated/0", AndroidMapping.volumeRoot("/storage/emulated/0/Android/data/$pkg/files", pkg))
        assertEquals("/storage/1A2B-3C4D", AndroidMapping.volumeRoot("/storage/1A2B-3C4D/Android/data/$pkg/files", pkg))
        assertNull(AndroidMapping.volumeRoot("/data/user/0/$pkg/files", pkg))
    }

    @Test
    fun `forbidden app dirs on every volume`() {
        val pkg = "io.rcontrol.mobile"
        assertEquals(
            listOf(
                "/data/data/$pkg",
                "/data/user/0/$pkg",
                "/storage/emulated/0/Android/data/$pkg",
                "/storage/emulated/0/Android/obb/$pkg",
                "/storage/1A2B-3C4D/Android/data/$pkg",
                "/storage/1A2B-3C4D/Android/obb/$pkg",
            ),
            AndroidMapping.forbiddenDirs(pkg, "/data/user/0/$pkg", listOf("/storage/emulated/0", "/storage/1A2B-3C4D")),
        )
    }
}
