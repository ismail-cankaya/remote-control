package io.rcontrol.agent.identity

import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Files
import java.nio.file.Path

class FileKeyMaterialTest {
    @TempDir
    lateinit var dir: Path

    @Test
    fun `FileKeyMaterial reloads same fingerprint`() {
        val a = FileKeyMaterial.loadOrCreate(dir, "Telefonum")
        assertEquals(32, a.fingerprint.size)
        assertTrue(Files.exists(dir.resolve(FileKeyMaterial.FILE_NAME)))
        val b = FileKeyMaterial.loadOrCreate(dir, "Telefonum")
        assertArrayEquals(a.fingerprint, b.fingerprint)
        assertTrue(a.keyManagers.isNotEmpty())
    }
}
