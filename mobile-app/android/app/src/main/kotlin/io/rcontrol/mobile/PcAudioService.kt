package io.rcontrol.mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.rcontrol.agent.audio.PcAudioStatus
import io.rcontrol.agent.audio.PcAudioTarget

/**
 * Bilgisayarın sesini ekran kapalıyken de çalan ön plan servisi (ADR-0047 §7). Bildiriminde
 * **Durdur** vardır. Süren dinlemeyi [Center] tutar: arayüz kapanıp açılınca durum oradan okunur.
 * Token Intent'e yazılmaz.
 */
class PcAudioService : Service() {
    private var player: PcAudioPlayer? = null
    private val wake by lazy {
        getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "rcontrol:pcaudio").apply { setReferenceCounted(false) }
    }

    @Suppress("DEPRECATION") // ekran kapalıyken yalnız bu kip geçerli
    private val wifi by lazy {
        applicationContext.getSystemService(WifiManager::class.java)
            .createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "rcontrol:pcaudio").apply { setReferenceCounted(false) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        Center.service = this
        val request = Center.takeRequest()
        when {
            intent?.action == ACTION_STOP -> stopSelf()
            request != null -> play(request, Center.bufferMs)
            player == null -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun play(target: PcAudioTarget, bufferMs: Int) {
        val old = player
        val main = Handler(Looper.getMainLooper())
        lateinit var p: PcAudioPlayer
        p = PcAudioPlayer(this, target, bufferMs) { s ->
            main.post {
                if (player !== p) return@post
                Center.update(s)
                if (s is PcAudioStatus.Failed || s == PcAudioStatus.Stopped) stopSelf() else refresh()
            }
        }
        player = p
        old?.stop()
        wake.acquire(MAX_MS)
        wifi.acquire()
        p.start()
    }

    private fun refresh() =
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification())

    override fun onDestroy() {
        player?.stop()
        player = null
        if (wake.isHeld) wake.release()
        if (wifi.isHeld) wifi.release()
        // Hata durumu yazılı kalsın; süren dinleme bitmişse kapalı görünsün.
        if (Center.service === this) Center.service = null
        if (Center.active && !Center.pending) Center.update(PcAudioStatus.Stopped)
        super.onDestroy()
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.pc_audio_channel), NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, PcAudioService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(getString(R.string.pc_audio_title, Center.name))
            .setContentText(
                getString(
                    when (Center.status) {
                        PcAudioStatus.Playing -> R.string.pc_audio_playing
                        PcAudioStatus.Reconnecting -> R.string.pc_audio_reconnecting
                        else -> R.string.pc_audio_connecting
                    },
                ),
            )
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setForegroundServiceBehavior31()
            .addAction(Notification.Action.Builder(null, getString(R.string.agent_stop), stop).build())
            .build()
    }

    /** Android 12+ ön plan bildirimini 10 saniye geciktirmesin. */
    private fun Notification.Builder.setForegroundServiceBehavior31() = apply {
        if (android.os.Build.VERSION.SDK_INT >= 31) {
            setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
    }

    /** Süren dinleme; yalnız ana iş parçacığından kullanılır. */
    object Center {
        var status: PcAudioStatus = PcAudioStatus.Stopped
            private set
        var deviceId: String? = null
            private set
        var name: String = ""
            private set
        val active get() = status != PcAudioStatus.Stopped && status !is PcAudioStatus.Failed

        /** Arayüz açıkken durum değişince çağrılır. */
        var onChange: (() -> Unit)? = null
        private var request: PcAudioTarget? = null
        var bufferMs = 0
            private set
        val pending get() = request != null

        /** `startForeground` çağırmış servis. */
        var service: PcAudioService? = null

        fun takeRequest(): PcAudioTarget? = request.also { request = null }

        fun update(s: PcAudioStatus) {
            status = s
            onChange?.invoke()
        }

        fun start(ctx: Context, device: String, deviceName: String, target: PcAudioTarget, buffer: Int) {
            deviceId = device
            name = deviceName
            request = target
            bufferMs = buffer
            update(PcAudioStatus.Connecting)
            try {
                ctx.startForegroundService(Intent(ctx, PcAudioService::class.java))
            } catch (e: IllegalStateException) { // arka plandan başlatılamaz (Android 12+)
                Log.w("PcAudio", "servis başlatılamadı", e)
                request = null
                update(PcAudioStatus.Failed("connection"))
            }
        }

        fun stop() {
            request = null
            // Servis henüz açılıyorsa isteksiz kaldığını görüp kendisi kapanır; şimdi durdurmak
            // `startForeground` çağrılmadan bittiği için uygulamayı çökertirdi.
            service?.stopSelf()
            update(PcAudioStatus.Stopped)
        }
    }

    private companion object {
        const val CHANNEL = "pc_audio"
        const val NOTIFICATION_ID = 47802
        const val ACTION_STOP = "io.rcontrol.mobile.PC_AUDIO_STOP"

        /** Unutulan dinleme pili sonsuza dek tüketmesin. */
        const val MAX_MS = 12 * 60 * 60 * 1000L
    }
}
