package io.rcontrol.agent.child

import io.rcontrol.agent.netguard.GuardVault
import io.rcontrol.agent.netguard.PasswordResult
import java.io.File
import kotlin.io.path.createTempDirectory
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue

class ChildModeTest {
    private val dir = createTempDirectory().toFile()
    private val file = File(dir, "child.json")
    private val sys = SystemPackages("rc", setOf("ui", "klavye"), setOf("telefon"))

    private fun started(minutes: Int = 0) = ChildMode(file).apply {
        assertTrue(configure(ChildMode.Config(setOf("oyun"), minutes)))
        assertTrue(start())
    }

    private fun ChildMode.open(pkg: String, cls: String = "x", leaving: Boolean = false): Boolean {
        window(pkg, cls, sys, leaving)
        return covered
    }

    @Test
    fun `yalnız izinli uygulama ve telefon açılır`() {
        val m = started()
        assertTrue(m.covered)
        assertFalse(m.open("oyun"))
        assertFalse(m.open("ui"), "durum çubuğu oyunu kapatmaz")
        assertTrue(m.open("ayarlar"))
        assertTrue(m.open("ui"), "durum çubuğu kapalı ekranı açmaz")
        assertTrue(m.open("klavye"))
        assertFalse(m.open("telefon"))
        assertTrue(m.open("launcher"))
    }

    @Test
    fun `kendi uygulamamız kapalıdır, çıkış onayı açıktır`() {
        val m = started()
        m.open("oyun")
        assertFalse(m.open("rc", "android.widget.FrameLayout"), "kapatan ekranın kendi olayı")
        assertTrue(m.open("rc", "rc.MainActivity"))
        assertFalse(m.open("rc", "rc.child.ExitActivity", leaving = true))
    }

    @Test
    fun `bölünmüş ekranda tek kapalı uygulama yeter, geçiş anı sayılmaz`() {
        val m = started()
        m.open("oyun")
        m.visible(setOf("oyun", "launcher"), sys, false)
        assertFalse(m.covered)
        m.visible(setOf("oyun"), sys, false)
        m.visible(setOf("oyun", "video"), sys, false)
        assertFalse(m.covered)
        m.visible(setOf("oyun", "video"), sys, false)
        assertTrue(m.covered)
        m.visible(setOf("ui"), sys, false)
        m.visible(emptySet(), sys, false)
        assertTrue(m.covered)
        repeat(2) { m.visible(setOf("oyun"), sys, false) }
        assertFalse(m.covered)
        repeat(2) { m.visible(setOf("rc"), sys, false) }
        assertTrue(m.covered)
    }

    @Test
    fun `süre yalnız ekran açıkken işler, dolunca telefon açık kalır`() {
        val m = started(minutes = 1)
        m.open("oyun")
        var t = 1_000L
        m.tick(t, true)
        repeat(30) { t += 1_000; m.tick(t, true) }
        assertEquals(30_000L, m.leftMs)
        repeat(100) { t += 1_000; m.tick(t, false) }
        t += 3_600_000 // telefon uyudu
        m.tick(t, true)
        assertEquals(25_000L, m.leftMs)
        repeat(25) { t += 1_000; m.tick(t, true) }
        assertEquals(0L, m.leftMs)
        assertTrue(m.covered)
        assertTrue(m.open("oyun"))
        assertFalse(m.open("telefon"))
        assertEquals(0L, ChildMode(file).leftMs, "yeniden başlatmak süre vermez")
    }

    @Test
    fun `yeniden başlayınca sürer, açıkken ayar değişmez`() {
        started(minutes = 5)
        val m = ChildMode(file)
        assertTrue(m.active && m.covered)
        assertEquals(300_000L, m.leftMs)
        assertFalse(m.configure(ChildMode.Config(setOf("ayarlar"))))
        m.stop()
        assertFalse(m.covered || ChildMode(file).active)
        assertNull(m.leftMs)
        assertFalse(m.open("ayarlar"), "kapalıyken karışmaz")
    }

    @Test
    fun `uygulama seçilmeden başlamaz`() {
        val m = ChildMode(file)
        assertFalse(m.start())
        assertFalse(m.configure(ChildMode.Config(setOf("a"), minutes = -1)))
        file.writeText("bozuk")
        assertFalse(ChildMode(file).active)
    }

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
