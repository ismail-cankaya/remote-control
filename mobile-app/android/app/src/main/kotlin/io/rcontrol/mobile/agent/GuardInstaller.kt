package io.rcontrol.mobile.agent

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri

/** Güvenlik ağı motorunu kurar ve kaldırır (ADR-0088). Yalnız telefonun başındaki sayfa çağırır. */
class GuardInstaller(private val activity: Activity) {
    private val ctx = activity.applicationContext
    private val apk = ApkInstaller(activity, "network-guard", status)

    /** `installed` sürümü ya da null, `running`, `percent` (inmiyorsa null). */
    data class State(val installed: String?, val running: Boolean, val percent: Int?)

    fun state() = State(installed()?.versionName, status.running, status.percent)

    /** Sonuç adı; `netguard_ui` `GuardSetupResult` ile aynı. */
    suspend fun install(): String = apk.install { ApkSource(BinderGuardEngine.PACKAGE, VERSION, APK) }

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

    companion object {
        /** `windows-agent/internal/driversetup/guard.go` ile aynı sürüm; oradaki test denetler. */
        const val VERSION = "1.0.0"
        private const val APK =
            "https://github.com/ismail-cankaya/network-guard/releases/download/v$VERSION/network-guard.apk"

        private val status = ApkInstaller.Status()
    }
}
