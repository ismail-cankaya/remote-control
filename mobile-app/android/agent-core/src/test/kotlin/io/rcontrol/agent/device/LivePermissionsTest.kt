package io.rcontrol.agent.device

import kotlinx.coroutines.async
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.yield
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class LivePermissionsTest {
    private val none = Permissions(
        accessibility = false,
        allFiles = false,
        notificationPolicy = false,
        batteryOptimization = false,
        notifications = false,
    )

    @Test
    fun `permission granted in system settings is seen on next read and announced`() = runBlocking {
        var system = none
        val live = LivePermissions { system }
        assertFalse(live.current().allFiles)
        val changed = async { withTimeout(2000) { live.changes.first() } }
        yield()
        system = none.copy(allFiles = true) // uygulama açılmadan Ayarlar'dan verildi
        assertTrue(live.current().allFiles)
        changed.await()
    }

    @Test
    fun `unchanged read does not announce`() = runBlocking {
        var reads = 0
        val live = LivePermissions { reads++; none }
        live.current()
        live.current()
        assertEquals(3, reads) // ilk değer + iki taze okuma
        assertEquals(0, live.changes.replayCache.size)
    }
}
