package io.rcontrol.agent.calls

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class RingerHoldTest {
    private class Fake(start: Int) : Ringer {
        var real = start
        var fails = false
        override var doNotDisturb = false
        override var held = false
        override var mode: Int
            get() = if (doNotDisturb) 0 else real
            set(v) {
                if (fails) throw SecurityException()
                doNotDisturb = false // Android böyle davranır
                real = v
            }
    }

    @Test
    fun `ringer goes to vibrate and comes back even after the process died`() {
        val r = Fake(2)
        assertTrue(RingerHold(r).quiet())
        assertEquals(1, r.real)
        RingerHold(r).restore()
        assertEquals(2, r.real)
        assertFalse(r.held)
        r.real = 1 // sonra kullanıcı titreşime aldı: dokunulmaz
        RingerHold(r).restore()
        assertEquals(1, r.real)
    }

    @Test
    fun `already quiet phone and the user's own choice are left alone`() {
        for (mode in listOf(0, 1)) {
            val r = Fake(mode)
            assertTrue(RingerHold(r).quiet())
            RingerHold(r).restore()
            assertEquals(mode, r.real)
        }
        val r = Fake(2)
        RingerHold(r).quiet()
        r.real = 0
        RingerHold(r).restore()
        assertEquals(0, r.real)
        assertFalse(r.held)
    }

    @Test
    fun `do not disturb that starts meanwhile is kept and the ringer returns after it`() {
        val r = Fake(2)
        RingerHold(r).quiet()
        r.doNotDisturb = true
        RingerHold(r).restore()
        assertTrue(r.doNotDisturb)
        assertTrue(r.held)
        r.doNotDisturb = false
        RingerHold(r).restore()
        assertEquals(2, r.real)
    }

    @Test
    fun `refused change is reported and a refused restore is retried`() {
        val r = Fake(2).apply { fails = true }
        assertFalse(RingerHold(r).quiet())
        r.fails = false
        RingerHold(r).quiet()
        r.fails = true
        RingerHold(r).restore()
        assertTrue(r.held)
        r.fails = false
        RingerHold(r).restore()
        assertEquals(2, r.real)
    }
}
