package io.rcontrol.agent.update

import java.io.File
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class UpdateManifestTest {
    private val dir = File(System.getProperty("rc.vectors")).resolve("update")
    private val raw = dir.resolve("update.json").readText()
    private val key = KeyFactory.getInstance("RSA").generatePublic(
        X509EncodedKeySpec(Base64.getDecoder().decode(dir.resolve("public_key.txt").readText().trim())),
    )

    @Test
    fun `imzalı bildirim okunur`() {
        val m = UpdateManifest.parse(raw, key)!!
        assertEquals("6.1.0", m.version)
        assertEquals("dd37c2d7274f7ea982cb83390c36918fee9ce8889073c44b68cdc00bdb8c3e04", m.apkSha256)
        assertEquals("Yeni: \"ekran kaydı\"\nDüzeltmeler", m.notes["tr"])
        assertTrue(m.newerThan("6.0.9"))
        assertFalse(m.newerThan("6.1.0"))
        assertFalse(m.newerThan("6.10.0"))
        assertFalse(m.copy(apkSha256 = null).newerThan("6.0.0"))
    }

    @Test
    fun `değiştirilen, başka anahtarla imzalanan ve bozuk bildirim okunmaz`() {
        val other = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair().public
        assertNull(UpdateManifest.parse(raw, other))
        assertNull(UpdateManifest.parse(raw.replaceFirst("6.1.0", "6.2.0"), key))
        assertNull(UpdateManifest.parse("<html>", key))
        assertNull(UpdateManifest.parse("{}", key))
    }
}
