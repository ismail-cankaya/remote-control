package io.rcontrol.agent.update

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.security.PublicKey
import java.security.Signature
import java.util.Base64

/**
 * İmzası doğrulanmış sürüm bildirimi (update.json, ADR-0094). İmza, sürüm APK'sının anahtarıyladır:
 * telefon doğrulama anahtarını kendi imza sertifikasından alır.
 */
data class UpdateManifest(val version: String, val apkSha256: String?, val notes: Map<String, String>) {
    /** Yeni ve bu telefon için dosyası var. Eski bir bildirim sürümü geri almaz. */
    fun newerThan(current: String) = apkSha256 != null && compareVersions(version, current) > 0

    companion object {
        private val VERSION = Regex("""\d{1,4}\.\d{1,4}\.\d{1,4}""")
        private val SHA256 = Regex("[0-9a-fA-F]{64}")

        /** null: imza tutmadı ya da bildirim bozuk. */
        fun parse(raw: String, key: PublicKey): UpdateManifest? = runCatching {
            val env = Json.parseToJsonElement(raw).jsonObject
            val text = env.getValue("manifest").jsonPrimitive.content
            val ok = Signature.getInstance("SHA256withRSA").run {
                initVerify(key)
                update(text.toByteArray())
                verify(Base64.getDecoder().decode(env.getValue("signature").jsonPrimitive.content))
            }
            if (!ok) return null
            val m = Json.parseToJsonElement(text).jsonObject
            val version = m.getValue("version").jsonPrimitive.content
            if (m["app"]?.jsonPrimitive?.contentOrNull != "remote-control" || !VERSION.matches(version)) return null
            val sha = (m["android"] as? JsonObject)?.get("sha256")?.jsonPrimitive?.contentOrNull
            if (sha != null && !SHA256.matches(sha)) return null
            val notes = (m["notes"] as? JsonObject).orEmpty().mapNotNull { (k, v) -> v.jsonPrimitive.contentOrNull?.let { k to it } }
            UpdateManifest(version, sha?.lowercase(), notes.toMap())
        }.getOrNull()

        fun compareVersions(a: String, b: String): Int {
            val x = a.split('.').map { it.toIntOrNull() ?: 0 }
            val y = b.split('.').map { it.toIntOrNull() ?: 0 }
            for (i in 0 until maxOf(x.size, y.size)) {
                val c = x.getOrElse(i) { 0 }.compareTo(y.getOrElse(i) { 0 })
                if (c != 0) return c
            }
            return 0
        }
    }
}
