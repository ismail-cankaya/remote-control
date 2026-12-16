package io.rcontrol.mobile.agent

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.rcontrol.agent.identity.KeyMaterial
import java.math.BigInteger
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.spec.ECGenParameterSpec
import java.util.Date
import javax.net.ssl.KeyManager
import javax.net.ssl.KeyManagerFactory
import javax.security.auth.x500.X500Principal

/**
 * Telefonun TLS kimliği (ADR-0024): EC P-256 anahtar Android Keystore'da üretilir ve dışa
 * aktarılamaz; Keystore kendinden imzalı sertifikayı da üretir. TLS el sıkışmasındaki imza
 * Keystore'da atılır ([KeyManagerFactory] Keystore girdisini doğrudan kullanır).
 * Parmak izi = DER sertifikanın SHA-256'sı; anahtar uygulama kaldırılana dek aynı kalır.
 */
class KeystoreKeyMaterial private constructor(ks: KeyStore) : KeyMaterial {
    override val keyManagers: Array<KeyManager> =
        KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm())
            .apply { init(ks, null) }
            .keyManagers

    override val fingerprint: ByteArray =
        MessageDigest.getInstance("SHA-256").digest(ks.getCertificate(ALIAS).encoded)

    companion object {
        private const val ALIAS = "rc-agent-identity"

        @Synchronized
        fun loadOrCreate(deviceName: String): KeystoreKeyMaterial {
            val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            if (!ks.containsAlias(ALIAS)) generate(deviceName)
            return KeystoreKeyMaterial(ks)
        }

        private fun generate(deviceName: String) {
            val cn = deviceName.filter { it.isLetterOrDigit() && it.code < 128 || it == ' ' || it == '-' }
                .ifBlank { "rcontrol" }
            val now = System.currentTimeMillis()
            val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_SIGN)
                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                .setDigests(
                    KeyProperties.DIGEST_NONE, KeyProperties.DIGEST_SHA256,
                    KeyProperties.DIGEST_SHA384, KeyProperties.DIGEST_SHA512,
                )
                .setCertificateSubject(X500Principal("CN=$cn"))
                .setCertificateSerialNumber(BigInteger(63, SecureRandom()).add(BigInteger.ONE))
                .setCertificateNotBefore(Date(now - 86_400_000L))
                .setCertificateNotAfter(Date(now + 100L * 365 * 86_400_000L))
                .build()
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").apply {
                initialize(spec)
                generateKeyPair()
            }
        }
    }
}
