package io.rcontrol.agent.backup

import io.rcontrol.agent.store.Sealer
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.File
import java.security.GeneralSecurityException

class AutoBackupTest {
    @TempDir
    lateinit var dir: File

    private val flip = object : Sealer {
        override fun seal(plain: ByteArray) = plain.map { (it.toInt() xor 0x55).toByte() }.toByteArray()
        override fun open(sealed: ByteArray) =
            if (sealed.isEmpty()) throw GeneralSecurityException() else seal(sealed)
    }

    private fun entry(id: String, token: String = "tok") = AutoBackupEntry(
        BackupTarget(id, listOf("192.168.1.20" to 47800), "ff", token, "D:\\Yedek"), HomeNetwork("192.168.1.1", 24), 5,
    )

    @Test
    fun `ev agi`() {
        val home = HomeNetwork("192.168.1.1", 24)
        assertTrue(home.contains("192.168.1.250"))
        for (h in listOf("192.168.2.5", "100.64.0.3", "pc.local", "192.168.1", "192.168.1.300", "fe80::1", "")) {
            assertFalse(home.contains(h), h)
        }
        assertFalse(HomeNetwork("192.168.1.1", 0).contains("8.8.8.8"))
        assertTrue(HomeNetwork("10.0.0.1", 32).contains("10.0.0.1"))
    }

    @Test
    fun `sifreli saklar, bozuk dosyada kapali sayar`() {
        val f = File(dir, "a.bin")
        val s = AutoBackupStore(f, flip)
        s.put(entry("a"))
        s.put(entry("b"))
        s.put(entry("a").copy(allFolders = true))
        assertEquals(2, s.list().size)
        assertTrue(s.get("a")!!.allFolders)
        assertFalse(f.readBytes().decodeToString().contains("tok"))
        f.writeBytes(byteArrayOf())
        assertEquals(emptyList<AutoBackupEntry>(), s.list())
        f.writeBytes(flip.seal("{".encodeToByteArray()))
        assertEquals(emptyList<AutoBackupEntry>(), s.list())
    }

    @Test
    fun `eslesme kalkinca silinir, token ve adres yenilenir`() {
        val f = File(dir, "a.bin")
        val s = AutoBackupStore(f, flip)
        s.put(entry("a").copy(lastError = "unpaired"))
        s.put(entry("b"))
        s.sync(listOf(BackupTarget("a", listOf("192.168.1.99" to 1), "ee", "yeni", "")))
        val a = s.list().single()
        assertEquals(BackupTarget("a", listOf("192.168.1.99" to 1), "ee", "yeni", "D:\\Yedek"), a.target)
        assertEquals(5, a.since)
        assertNull(a.lastError)
        s.remove("a")
        s.update("a") { it.copy(lastDone = 3) } // kapatılmış kayıt geri gelmez
        assertNull(s.get("a"))
        assertFalse(f.exists())
    }
}
