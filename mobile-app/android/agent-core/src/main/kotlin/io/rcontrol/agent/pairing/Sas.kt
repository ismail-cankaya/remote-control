package io.rcontrol.agent.pairing

import java.nio.ByteBuffer
import java.security.MessageDigest
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** SAS ve taahhüt algoritması (protocol/README.md §6, ADR-0017). */
object Sas {
    private const val COMMIT_LABEL = "rcontrol-commit-v1"
    private const val SAS_LABEL = "rcontrol-sas-v1"

    fun commitment(na: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").run {
            update(COMMIT_LABEL.toByteArray(Charsets.UTF_8))
            update(na)
            digest()
        }

    /** 6 haneli SAS; [fingerprint] ajanın kendi sertifikasının 32 baytlık özeti. */
    fun code(na: ByteArray, nc: ByteArray, fingerprint: ByteArray, clientId: String): String {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(na + nc, "HmacSHA256"))
        mac.update(SAS_LABEL.toByteArray(Charsets.UTF_8))
        mac.update(fingerprint)
        mac.update(clientId.toByteArray(Charsets.UTF_8))
        val n = ByteBuffer.wrap(mac.doFinal(), 0, 4).int.toUInt().toLong()
        return "%06d".format(n % 1_000_000)
    }
}
