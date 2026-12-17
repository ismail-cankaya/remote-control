package io.rcontrol.agent.identity

import javax.net.ssl.KeyManager

/**
 * TLS sunucu kimliği. Android'de Keystore'daki dışa aktarılamayan anahtar,
 * JVM/test'te PKCS12 dosyası ([FileKeyMaterial]).
 */
interface KeyMaterial {
    val keyManagers: Array<KeyManager>

    /** DER sertifikanın SHA-256'sı, 32 bayt (kumanda bunu sabitler). */
    val fingerprint: ByteArray
}
