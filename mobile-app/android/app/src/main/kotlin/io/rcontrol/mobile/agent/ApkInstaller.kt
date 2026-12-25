package io.rcontrol.mobile.agent

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** İnecek APK; [sha256] null ise yalnız ad, sürüm ve imza denetlenir. */
data class ApkSource(val packageName: String, val version: String, val url: String, val sha256: String? = null)

/**
 * APK'yı indirir, denetler ve Android'in onayıyla kurar (ADR-0088, ADR-0094). Dosya ancak bu
 * uygulamayla aynı anahtarla imzalıysa kurulur. Yalnız telefonun başındaki sayfalar çağırır.
 */
class ApkInstaller(private val activity: Activity, private val name: String, private val status: Status) {
    /** Sayfa kapanıp açılsa da süren kurulum görünür: süreç boyunca tek nesne. */
    class Status {
        @Volatile var running = false
        @Volatile var percent: Int? = null
    }

    private val ctx = activity.applicationContext

    /**
     * "done", "cancelled", "waiting", "busy", "permission", "offline", "missing", "untrusted" ya da
     * "failed". [source] kilit alındıktan sonra sorulur; sonuç adı dönerse kurulum orada biter.
     */
    suspend fun install(source: suspend () -> Any): String {
        if (status.running) return "busy"
        if (!ctx.packageManager.canRequestPackageInstalls()) {
            val opened = runCatching {
                activity.startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${ctx.packageName}")),
                )
            }.isSuccess
            return if (opened) "permission" else "failed"
        }
        status.running = true
        val apk = File(ctx.cacheDir, "$name.apk")
        return try {
            val from = when (val s = source()) {
                is ApkSource -> s
                else -> return s.toString()
            }
            withContext(Dispatchers.IO) { download(from, apk) }?.let { return it }
            status.percent = null
            if (!withContext(Dispatchers.IO) { trusted(from, apk) }) return "untrusted"
            commit(from, apk)
        } catch (_: IOException) {
            "failed"
        } catch (_: SecurityException) { // kurumun ilkesi yüklemeyi kapatmış olabilir
            "failed"
        } finally {
            apk.delete()
            status.percent = null
            status.running = false
        }
    }

    /** null: indi. HttpURLConnection https'ten http'ye yönlendirmeyi izlemez. */
    private fun download(from: ApkSource, to: File): String? {
        val c = try {
            URL(from.url).openConnection() as HttpURLConnection
        } catch (_: IOException) {
            return "offline"
        }
        try {
            c.connectTimeout = TIMEOUT_MS
            c.readTimeout = TIMEOUT_MS
            if (c.responseCode != HttpURLConnection.HTTP_OK) return "missing"
            val size = c.contentLengthLong
            val digest = MessageDigest.getInstance("SHA-256")
            c.inputStream.use { input ->
                to.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    var n = 0L
                    while (true) {
                        val k = input.read(buf)
                        if (k < 0) break
                        n += k
                        if (n > MAX_BYTES) return "untrusted"
                        digest.update(buf, 0, k)
                        out.write(buf, 0, k)
                        if (size > 0) status.percent = (n * 100 / size).toInt()
                    }
                    if (size > 0 && n != size) return "offline"
                }
            }
            val got = digest.digest().joinToString("") { "%02x".format(it) }
            return if (from.sha256 != null && got != from.sha256) "untrusted" else null
        } catch (_: IOException) {
            return "offline"
        } finally {
            c.disconnect()
        }
    }

    private fun trusted(from: ApkSource, apk: File): Boolean {
        val pm = ctx.packageManager
        val info = pm.getPackageArchiveInfo(apk.path, PackageManager.GET_SIGNING_CERTIFICATES) ?: return false
        val own = pm.getPackageInfo(ctx.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        val keys = signers(info)
        return info.packageName == from.packageName && info.versionName == from.version &&
            keys.isNotEmpty() && keys == signers(own)
    }

    private fun signers(p: PackageInfo): Set<String> =
        p.signingInfo?.apkContentsSigners.orEmpty().map { it.toCharsString() }.toSet()

    private suspend fun commit(from: ApkSource, apk: File): String {
        val installer = ctx.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(from.packageName)
            setSize(apk.length())
        }
        val id = installer.createSession(params)
        val done = CompletableDeferred<String>()
        val action = "${ctx.packageName}.INSTALL.$name"
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != id) return
                when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                    PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                        @Suppress("DEPRECATION")
                        val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                        if (ask == null || runCatching { activity.startActivity(ask) }.isFailure) done.complete("failed")
                    }
                    PackageInstaller.STATUS_SUCCESS -> done.complete("done")
                    PackageInstaller.STATUS_FAILURE_ABORTED -> done.complete("cancelled")
                    else -> done.complete("failed")
                }
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ctx.registerReceiver(receiver, IntentFilter(action), Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag") // yanlış oturum numarası yok sayılır
            ctx.registerReceiver(receiver, IntentFilter(action))
        }
        var committed = false
        try {
            installer.openSession(id).use { s ->
                withContext(Dispatchers.IO) {
                    s.openWrite(name, 0, apk.length()).use { out ->
                        apk.inputStream().use { it.copyTo(out) }
                        s.fsync(out)
                    }
                }
                // Android sonucu bu niyete ekler: değiştirilebilir olmalı, hedefi bu uygulamadır.
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                    (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
                val back = PendingIntent.getBroadcast(ctx, id, Intent(action).setPackage(ctx.packageName), flags)
                s.commit(back.intentSender)
                committed = true
            }
            return withTimeoutOrNull(ANSWER_MS) { done.await() } ?: "waiting"
        } finally {
            ctx.unregisterReceiver(receiver)
            if (!committed) runCatching { installer.abandonSession(id) }
        }
    }

    companion object {
        const val TIMEOUT_MS = 30_000
        private const val ANSWER_MS = 5 * 60_000L
        private const val MAX_BYTES = 300L shl 20
    }
}
