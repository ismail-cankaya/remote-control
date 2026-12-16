package io.rcontrol.agent.discovery

import io.rcontrol.agent.server.PROTOCOL_VERSION

/**
 * mDNS/DNS-SD duyurusunun içeriği (Go `discovery.TXT` ile aynı; ADR-0014): `_rcontrol._tcp`,
 * TXT `v, id, name, platform, fp`. Her `anahtar=değer` ≤ 255 bayt; uzun ad UTF-8 karakter
 * sınırında kırpılır. Örnek adı cihaz adıdır, 63 bayta (DNS etiketi) kırpılır.
 */
object MdnsTxt {
    const val SERVICE_TYPE = "_rcontrol._tcp"

    fun record(deviceId: String, name: String, fingerprintHex: String): List<Pair<String, String>> = listOf(
        "v" to PROTOCOL_VERSION.toString(),
        "id" to deviceId,
        "name" to clip(name, 255 - "name=".length),
        "platform" to "android",
        "fp" to fingerprintHex,
    )

    fun instanceName(name: String): String = clip(name, 63)

    /** [s]'yi UTF-8'de en çok [maxBytes] bayta, karakter (vekil çift dahil) bölmeden kırpar. */
    fun clip(s: String, maxBytes: Int): String {
        var bytes = 0
        var i = 0
        while (i < s.length) {
            val cp = s.codePointAt(i)
            val n = String(Character.toChars(cp)).toByteArray(Charsets.UTF_8).size
            if (bytes + n > maxBytes) break
            bytes += n
            i += Character.charCount(cp)
        }
        return s.substring(0, i)
    }
}
