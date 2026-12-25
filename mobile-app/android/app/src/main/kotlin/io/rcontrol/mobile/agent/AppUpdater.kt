package io.rcontrol.mobile.agent

import android.app.Activity
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import io.rcontrol.agent.update.UpdateManifest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayInputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.PublicKey
import java.security.cert.CertificateFactory

/**
 * Uygulamanın kendi güncellemesi (ADR-0094). Bildirimi uygulamanın kendi imza sertifikasıyla
 * doğrular; APK'nın özeti, adı, sürümü ve imzası da tutmadan kurulmaz.
 */
class AppUpdater(activity: Activity) {
    private val ctx = activity.applicationContext
    private val apk = ApkInstaller(activity, "remote-control", status)

    val running get() = status.running
    val percent get() = status.percent
    val current: String get() = ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName.orEmpty()

    /** Bildirim ya da neden: "offline", "missing", "untrusted", "unsupported". */
    suspend fun check(): Any = withContext(Dispatchers.IO) {
        val key = if (ctx.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) null else ownKey()
        if (key == null) return@withContext "unsupported"
        val c = try {
            URL("${BASE}latest/download/update.json").openConnection() as HttpURLConnection
        } catch (_: IOException) {
            return@withContext "offline"
        }
        try {
            c.connectTimeout = ApkInstaller.TIMEOUT_MS
            c.readTimeout = ApkInstaller.TIMEOUT_MS
            when (c.responseCode) {
                HttpURLConnection.HTTP_OK -> {}
                HttpURLConnection.HTTP_NOT_FOUND -> return@withContext "missing"
                else -> return@withContext "offline"
            }
            val raw = c.inputStream.use { it.readNBytesCompat(MAX_MANIFEST + 1) }
            if (raw.size > MAX_MANIFEST) return@withContext "untrusted"
            UpdateManifest.parse(raw.decodeToString(), key) ?: "untrusted"
        } catch (_: IOException) {
            "offline"
        } finally {
            c.disconnect()
        }
    }

    suspend fun install(): String = apk.install {
        when (val m = check()) {
            is UpdateManifest -> if (m.newerThan(current)) {
                ApkSource(
                    ctx.packageName, m.version,
                    "${BASE}download/v${m.version}/RemoteControl-${m.version}.apk", m.apkSha256,
                )
            } else {
                "missing"
            }
            else -> m
        }
    }

    /** Sürüm APK'sının açık anahtarı (ADR-0033: RSA); hata ayıklama derlemesi güncellenmez. */
    private fun ownKey(): PublicKey? = runCatching {
        val own = ctx.packageManager.getPackageInfo(ctx.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        val cert = own.signingInfo!!.apkContentsSigners.single()
        CertificateFactory.getInstance("X.509")
            .generateCertificate(ByteArrayInputStream(cert.toByteArray())).publicKey
            .takeIf { it.algorithm == "RSA" }
    }.getOrNull()

    companion object {
        private const val BASE = "https://github.com/ismail-cankaya/remote-control/releases/"
        private const val MAX_MANIFEST = 256 * 1024
        private val status = ApkInstaller.Status()
    }
}

/** `InputStream.readNBytes` Android 13'te geldi. */
private fun java.io.InputStream.readNBytesCompat(limit: Int): ByteArray {
    val out = java.io.ByteArrayOutputStream()
    val buf = ByteArray(8192)
    while (out.size() < limit) {
        val n = read(buf, 0, minOf(buf.size, limit - out.size()))
        if (n < 0) break
        out.write(buf, 0, n)
    }
    return out.toByteArray()
}
