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
import io.rcontrol.agent.device.Permissions
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow

/**
 * Ajanın beş iznini okur ve değişince [changes]'e yayar. Kaynaklar: erişilebilirlik hizmetinin
 * bağlanması/kopması, `ENABLED_ACCESSIBILITY_SERVICES` ayarı ve uygulamanın öne gelmesi
 * (`MainActivity.onResume` → [notifyChanged]; izin ekranından dönüş).
 */
class PermissionWatcher(private val ctx: Context) {
    @Volatile
    var current: Permissions = read(ctx)
        private set

    private val _changes = MutableSharedFlow<Unit>(extraBufferCapacity = 8)
    val changes: SharedFlow<Unit> = _changes.asSharedFlow()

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
        val p = read(ctx)
        if (p != current) {
            current = p
            _changes.tryEmit(Unit)
        }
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
