package io.rcontrol.agent.transfer

import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.holdWhileOpen
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class WakeGuardTest {
    private var acquired = 0
    private var released = 0
    private val activity = RefCountedActivity(onFirst = { acquired++ }, onLast = { released++ })

    @Test
    fun `first begin acquires, last close releases`() {
        val a = activity.begin()
        val b = activity.begin()
        assertEquals(1 to 0, acquired to released)
        a.close()
        assertEquals(1 to 0, acquired to released)
        b.close()
        assertEquals(1 to 1, acquired to released)
        assertEquals(0, activity.active)
        activity.begin().close()
        assertEquals(2 to 2, acquired to released)
    }

    @Test
    fun `double close is idempotent`() {
        val a = activity.begin()
        val b = activity.begin()
        a.close()
        a.close()
        assertEquals(1, activity.active)
        assertEquals(0, released)
        b.close()
        assertEquals(1, released)
    }

    @Test
    fun `connection drop closes its activities`() {
        val conn = ConnectionContext({}, {})
        conn.holdWhileOpen(activity)
        conn.holdWhileOpen(activity) // ikinci çağrı ikinci tutuş açmaz
        val t = activity.begin()
        assertEquals(2, activity.active)
        conn.fireClosed()
        assertEquals(1, activity.active)
        assertEquals(0, released)
        t.close()
        assertEquals(1, released)
    }

    @Test
    fun `no activity → no lock`() {
        RefCountedActivity(onFirst = { acquired++ }, onLast = { released++ })
        assertEquals(0 to 0, acquired to released)
        assertEquals(0, activity.active)
    }
}
