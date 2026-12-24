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

/**
 * Güvenlik ağı motorunu indirir, denetler ve Android'in onayıyla kurar (ADR-0088). APK ancak bu
 * uygulamayla aynı anahtarla imzalıysa kurulur. Yalnız telefonun başındaki sayfa çağırır.
 */
class GuardInstaller(private val activity: Activity) {
    private val ctx = activity.applicationContext

    /** `installed` sürümü ya da null, `running`, `percent` (inmiyorsa null). */
    data class State(val installed: String?, val running: Boolean, val percent: Int?)

    fun state() = State(installed()?.versionName, running, percent)

    /** Sonuç adı; `netguard_ui` `GuardSetupResult` ile aynı. */
    suspend fun install(): String {
        if (running) return "busy"
        if (!ctx.packageManager.canRequestPackageInstalls()) {
            val opened = runCatching {
                activity.startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${ctx.packageName}")),
                )
            }.isSuccess
            return if (opened) "permission" else "failed"
        }
        running = true
        val apk = File(ctx.cacheDir, "network-guard.apk")
        return try {
            withContext(Dispatchers.IO) { download(apk) }?.let { return it }
            percent = null
            if (!withContext(Dispatchers.IO) { trusted(apk) }) return "untrusted"
            commit(apk)
        } catch (_: IOException) {
            "failed"
        } catch (_: SecurityException) { // kurumun ilkesi yüklemeyi kapatmış olabilir
            "failed"
        } finally {
            apk.delete()
            percent = null
            running = false
        }
    }

    /** Android'in kaldırma onayını açar; kaldırıldığı `guard.setup`'tan anlaşılır. */
    fun uninstall(): Boolean = runCatching {
        @Suppress("DEPRECATION") // PackageInstaller.uninstall da aynı onayı sorar
        activity.startActivity(Intent(Intent.ACTION_UNINSTALL_PACKAGE, Uri.parse("package:${BinderGuardEngine.PACKAGE}")))
    }.isSuccess

    private fun installed(): PackageInfo? = try {
        ctx.packageManager.getPackageInfo(BinderGuardEngine.PACKAGE, 0)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    /** null: indi. HttpURLConnection https'ten http'ye yönlendirmeyi izlemez. */
    private fun download(to: File): String? {
        val c = try {
            URL(APK).openConnection() as HttpURLConnection
        } catch (_: IOException) {
            return "offline"
        }
        try {
            c.connectTimeout = TIMEOUT_MS
            c.readTimeout = TIMEOUT_MS
            val code = c.responseCode
            if (code != HttpURLConnection.HTTP_OK) return "missing"
            val size = c.contentLengthLong
            c.inputStream.use { input ->
                to.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    var n = 0L
                    while (true) {
                        val k = input.read(buf)
                        if (k < 0) break
                        n += k
                        if (n > MAX_BYTES) return "untrusted"
                        out.write(buf, 0, k)
                        if (size > 0) percent = (n * 100 / size).toInt()
                    }
                    if (size > 0 && n != size) return "offline"
                }
            }
            return null
        } catch (_: IOException) {
            return "offline"
        } finally {
            c.disconnect()
        }
    }

    private fun trusted(apk: File): Boolean {
        val pm = ctx.packageManager
        val info = pm.getPackageArchiveInfo(apk.path, PackageManager.GET_SIGNING_CERTIFICATES) ?: return false
        val own = pm.getPackageInfo(ctx.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        val keys = signers(info)
        return info.packageName == BinderGuardEngine.PACKAGE && info.versionName == VERSION &&
            keys.isNotEmpty() && keys == signers(own)
    }

    private fun signers(p: PackageInfo): Set<String> =
        p.signingInfo?.apkContentsSigners.orEmpty().map { it.toCharsString() }.toSet()

    private suspend fun commit(apk: File): String {
        val installer = ctx.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(BinderGuardEngine.PACKAGE)
            setSize(apk.length())
        }
        val id = installer.createSession(params)
        val done = CompletableDeferred<String>()
        val action = "${ctx.packageName}.NETWORK_GUARD_INSTALL"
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
                    s.openWrite("network-guard", 0, apk.length()).use { out ->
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
        /** `windows-agent/internal/driversetup/guard.go` ile aynı sürüm; oradaki test denetler. */
        const val VERSION = "1.0.0"
        private const val APK =
            "https://github.com/ismail-cankaya/network-guard/releases/download/v$VERSION/network-guard.apk"
        private const val TIMEOUT_MS = 30_000
        private const val ANSWER_MS = 5 * 60_000L
        private const val MAX_BYTES = 100L shl 20

        // Sayfa kapanıp açılsa da süren kurulum görünür.
        @Volatile private var running = false
        @Volatile private var percent: Int? = null
    }
}
