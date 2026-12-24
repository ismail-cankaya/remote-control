package io.rcontrol.mobile.call

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized

/**
 * Süren görüşmenin ön plan servisi (ADR-0067): ekran kapalıyken de ses sürer, mikrofon açıkken
 * bildirim hep görünür ve **Bitir** vardır. Ses arayüzdedir (flutter_webrtc); servis hiçbir ortam
 * açmaz. Süreç ölürse yeniden başlatılmaz.
 */
class CallService : Service() {
    private val wake by lazy {
        getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "rcontrol:call").apply { setReferenceCounted(false) }
    }

    @Suppress("DEPRECATION") // ekran kapalıyken yalnız bu kip geçerli
    private val wifi by lazy {
        applicationContext.getSystemService(WifiManager::class.java)
            .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "rcontrol:call").apply { setReferenceCounted(false) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val r = current
        try {
            show(r)
        } catch (e: RuntimeException) { // izin yok ya da uygulama görünür değil
            Log.w(TAG, "ön plana geçilemedi (${e.javaClass.simpleName})")
            if (r != null) onEnd?.invoke() // bildirimsiz görüşme sürmez
            stopSelf()
            return START_NOT_STICKY
        }
        service = this
        when {
            intent?.action == ACTION_END -> {
                onEnd?.invoke()
                stopSelf()
            }
            r == null -> stopSelf()
            else -> {
                wake.acquire(MAX_MS)
                wifi.acquire()
            }
        }
        return START_NOT_STICKY
    }

    private fun show(r: Request?) = startForeground(NOTIFICATION_ID, notification(r?.name.orEmpty()), type(r))

    private fun type(r: Request?): Int {
        var t = 0
        if (Build.VERSION.SDK_INT >= 30) {
            if (r?.mic == true) t = t or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            if (r?.camera == true) t = t or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
        }
        return if (t != 0) t else ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
    }

    override fun onDestroy() {
        if (wake.isHeld) wake.release()
        if (wifi.isHeld) wifi.release()
        if (service === this) service = null
        super.onDestroy()
    }

    private fun notification(name: String): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.call_channel), NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val end = PendingIntent.getService(
            this, 1, Intent(this, CallService::class.java).setAction(ACTION_END), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(localized(R.string.call_title, name))
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .apply { if (Build.VERSION.SDK_INT >= 31) setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE) }
            .addAction(Notification.Action.Builder(null, localized(R.string.call_end), end).build())
            .build()
    }

    /** [mic] ve [camera]: telefonunki de açılacak. */
    class Request(val name: String, val mic: Boolean, val camera: Boolean)

    /** Yalnız ana iş parçacığından kullanılır. */
    companion object {
        private const val TAG = "CallService"
        private const val CHANNEL = "call"
        private const val NOTIFICATION_ID = 47808
        private const val ACTION_END = "io.rcontrol.mobile.CALL_END"

        /** Unutulan görüşme pili sonsuza dek tüketmesin. */
        private const val MAX_MS = 12 * 60 * 60 * 1000L

        private var current: Request? = null

        /** `startForeground` çağırmış servis. */
        private var service: CallService? = null

        /** Bildirimdeki Bitir; arayüz görüşmeyi kapatır. */
        var onEnd: (() -> Unit)? = null

        /** Kamera görüşmede kullanılıyor; "Telefonu kamera yap" (ADR-0061) o sırada açılamaz. */
        val usesCamera get() = current?.camera == true

        /** Uygulama görünürken çağrılır; başlatılamazsa false. Sürerken çağrılırsa türü günceller. */
        fun start(ctx: Context, r: Request): Boolean {
            current = r
            service?.let {
                it.show(r)
                return true
            }
            return try {
                ctx.startForegroundService(Intent(ctx, CallService::class.java))
                true
            } catch (e: IllegalStateException) { // arka plandan başlatılamaz (Android 12+)
                Log.w(TAG, "servis başlatılamadı (${e.javaClass.simpleName})")
                current = null
                false
            }
        }

        fun stop() {
            current = null
            // Servis henüz açılıyorsa isteksiz kaldığını görüp kendisi kapanır; şimdi durdurmak
            // `startForeground` çağrılmadan bittiği için uygulamayı çökertirdi.
            service?.stopSelf()
        }
    }
}
