package io.rcontrol.agent.netguard

import kotlin.io.path.createTempDirectory
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

/** Çocuk modu digital-balance paketindedir; parolası bu uygulamanın kasasında durur (ADR-0099). */
class ChildPasswordTest {
    private val dir = createTempDirectory().toFile()

    @Test
    fun `parolası Güvenlik ağınınkinden ayrıdır`() {
        val child = GuardVault(dir, iterations = 10, name = "child-password")
        val guard = GuardVault(dir, iterations = 10)
        child.setPassword("1234")
        assertFalse(guard.passwordSet)
        guard.reset()
        assertEquals(PasswordResult.Ok, GuardVault(dir, iterations = 10, name = "child-password").check("phone", "1234"))
        repeat(5) { child.check("phone", "0000") }
        assertTrue(child.check("phone", "1234") is PasswordResult.Locked)
    }
}
