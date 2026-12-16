package io.rcontrol.agent.identity

import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.security.KeyStore
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import javax.net.ssl.KeyManager
import javax.net.ssl.KeyManagerFactory

/**
 * JVM/test kimliği: EC P-256 anahtar ve kendinden imzalı sertifika, PKCS12 dosyasında.
 * Android'de kullanılmaz (orada anahtar Keystore'dadır). Sertifika JDK `keytool` ile üretilir;
 * JDK'nın sertifika üretmek için genel bir API'si yoktur.
 */
class FileKeyMaterial private constructor(ks: KeyStore) : KeyMaterial {
    override val keyManagers: Array<KeyManager> =
        KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm())
            .apply { init(ks, PASSWORD) }
            .keyManagers

    override val fingerprint: ByteArray =
        MessageDigest.getInstance("SHA-256").digest(ks.getCertificate(ALIAS).encoded)

    companion object {
        const val FILE_NAME = "agent-identity.p12"
        private const val ALIAS = "rc"
        private val PASSWORD = "rcontrol".toCharArray()

        @Synchronized
        fun loadOrCreate(dir: Path, deviceName: String): FileKeyMaterial {
            Files.createDirectories(dir)
            val file = dir.resolve(FILE_NAME)
            if (!Files.exists(file)) create(file, deviceName)
            val ks = KeyStore.getInstance("PKCS12")
            Files.newInputStream(file).use { ks.load(it, PASSWORD) }
            return FileKeyMaterial(ks)
        }

        private fun create(file: Path, deviceName: String) {
            val tmp = file.resolveSibling("$FILE_NAME.tmp")
            Files.deleteIfExists(tmp)
            val cn = deviceName.filter { it.isLetterOrDigit() && it.code < 128 || it == ' ' || it == '-' }
                .ifBlank { "rcontrol" }
            val keytool = Path.of(System.getProperty("java.home"), "bin",
                if (System.getProperty("os.name").startsWith("Windows")) "keytool.exe" else "keytool")
            val p = ProcessBuilder(
                keytool.toString(), "-genkeypair", "-alias", ALIAS, "-keyalg", "EC", "-groupname", "secp256r1",
                "-sigalg", "SHA256withECDSA", "-validity", "36500", "-dname", "CN=$cn",
                "-keystore", tmp.toString(), "-storetype", "PKCS12",
                "-storepass", String(PASSWORD), "-keypass", String(PASSWORD),
            ).redirectErrorStream(true).start()
            val out = p.inputStream.bufferedReader().readText()
            check(p.waitFor(60, TimeUnit.SECONDS) && p.exitValue() == 0) { "keytool başarısız: $out" }
            Files.move(tmp, file, StandardCopyOption.ATOMIC_MOVE)
        }
    }
}
