package io.rcontrol.mobile.agent

import android.app.NotificationManager
import android.content.Context
import android.database.ContentObserver
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.rcontrol.agent.device.LivePermissions
import io.rcontrol.agent.device.Permissions
import kotlinx.coroutines.flow.SharedFlow

/**
 * Ajanın beş iznini okur ve değişince [changes]'e yayar. [current] her okumada tazedir
 * ([LivePermissions]): sistem Ayarları'ndan verilen/geri alınan izin bir sonraki istekte görülür.
 * Ayrıca anında haber kaynakları: erişilebilirlik hizmetinin bağlanması/kopması,
 * `ENABLED_ACCESSIBILITY_SERVICES` ayarı ve uygulamanın öne gelmesi (`MainActivity.onResume` →
 * [notifyChanged]; izin ekranından dönüş).
 */
class PermissionWatcher(private val ctx: Context) {
    private val live = LivePermissions { read(ctx) }

    val current: Permissions get() = live.current()

    val changes: SharedFlow<Unit> = live.changes

    private val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) = refresh()
    }

    fun start() {
        ctx.contentResolver.registerContentObserver(
            Settings.Secure.getUriFor(Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES), false, observer,
        )
        active = this
        refresh()
    }

    fun stop() {
        ctx.contentResolver.unregisterContentObserver(observer)
        if (active === this) active = null
    }

    /** İzinleri yeniden okur; değiştiyse yayar. */
    fun refresh() {
        live.current()
    }

    companion object {
        /** Beş iznin şu anki durumu (ajan kapalıyken de okunabilir; izin ekranı). */
        fun read(ctx: Context): Permissions {
            val nm = ctx.getSystemService(NotificationManager::class.java)
            val pm = ctx.getSystemService(PowerManager::class.java)
            return Permissions(
                accessibility = RcAccessibilityService.connected,
                allFiles = allFilesGranted(ctx),
                notificationPolicy = nm.isNotificationPolicyAccessGranted,
                batteryOptimization = pm.isIgnoringBatteryOptimizations(ctx.packageName),
                notifications = nm.areNotificationsEnabled(),
                clipboard = AgentPrefs(ctx).clipboardEnabled,
                notificationSharing = AgentPrefs(ctx).notificationSharing,
                notificationAccess = RcNotificationListener.accessGranted(ctx),
                find = AgentPrefs(ctx).findEnabled,
                callSharing = AgentPrefs(ctx).callSharing,
            )
        }

        @Volatile
        private var active: PermissionWatcher? = null

        /** Bir izin değişmiş olabilir (erişilebilirlik hizmeti, `onResume`): ajan çalışıyorsa yeniden okur. */
        fun notifyChanged() {
            active?.refresh()
            listeners.forEach { it() }
        }

        /** Ajan açık olmasa da haber almak isteyenler (platform kanalı → `agent.permissionsChanged`). */
        val listeners = java.util.concurrent.CopyOnWriteArrayList<() -> Unit>()

        /** Android 11+: "Tüm dosyalara erişim"; Android 10: depolama izni (eski depolama kipi). */
        @Suppress("DEPRECATION")
        fun allFilesGranted(ctx: Context): Boolean =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                Environment.isExternalStorageManager()
            } else {
                ctx.checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                    android.content.pm.PackageManager.PERMISSION_GRANTED
            }
    }
}
