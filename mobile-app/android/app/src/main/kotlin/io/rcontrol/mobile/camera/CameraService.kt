package io.rcontrol.mobile.camera

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import io.rcontrol.agent.camera.CameraConfig
import io.rcontrol.agent.camera.CameraManager
import io.rcontrol.agent.camera.CameraPhase
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import io.rcontrol.mobile.agent.AgentService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Telefon kamerasının ön plan servisi (ADR-0061). Android arka planda yalnız uygulama görünürken
 * başlatılmış `camera` türü serviste kamera kullandırır; bu yüzden servis **Kamerayı başlat**'a
 * basılınca başlar, bilgisayar beklenirken de durur ve kamera kapanınca biter. Bildirimde
 * **Durdur** vardır. Süreç ölürse yeniden başlatılmaz: kamera kendiliğinden açılmaz.
 */
class CameraService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var job: Job? = null
    private var camera: CameraManager? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val request = pending.also { pending = null }
        try {
            startForeground(NOTIFICATION_ID, notification(localized(R.string.camera_starting)), ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA)
        } catch (e: RuntimeException) { // izin yok ya da uygulama görünür değil
            Log.w(TAG, "ön plana geçilemedi (${e.javaClass.simpleName})")
            stopSelf()
            return START_NOT_STICKY
        }
        when {
            intent?.action == ACTION_STOP -> scope.launch {
                // Kameranın kapanması sürebilir: arayüzü bekletmez.
                withContext(Dispatchers.Default) { camera?.disable() }
                stopSelf()
            }
            request != null -> run(request)
            job == null -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun run(r: Request) {
        val cam = AgentService.state.value.core?.camera ?: return stopSelf()
        camera = cam
        job?.cancel()
        job = scope.launch {
            withContext(Dispatchers.Default) { cam.enable(r.clientId, r.config) }
            cam.status.collect { s ->
                val text = when (s.phase) {
                    CameraPhase.OFF -> return@collect stopSelf()
                    CameraPhase.READY -> R.string.camera_ready
                    CameraPhase.STREAMING -> R.string.camera_live
                }
                getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(localized(text, r.name)))
            }
        }
    }

    override fun onDestroy() {
        scope.cancel()
        // Servis hangi yoldan biterse bitsin kamera açık kalmaz.
        // Kapanmışsa dokunulmaz: hemen ardından başlatılan yenisi durdurulmasın.
        camera?.takeIf { it.status.value.phase != CameraPhase.OFF }
            ?.let { cam -> CoroutineScope(Dispatchers.Default).launch { cam.disable() } }
        super.onDestroy()
    }

    private fun notification(title: String): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.camera_channel), NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, CameraService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(title)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .apply { if (Build.VERSION.SDK_INT >= 31) setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE) }
            .addAction(Notification.Action.Builder(null, localized(R.string.agent_stop), stop).build())
            .build()
    }

    /** [name]: bildirimdeki bilgisayar adı. */
    class Request(val clientId: String, val name: String, val config: CameraConfig)

    companion object {
        private const val TAG = "CameraService"
        private const val CHANNEL = "camera"
        private const val NOTIFICATION_ID = 47805
        private const val ACTION_STOP = "io.rcontrol.mobile.CAMERA_STOP"

        /** Yalnız ana iş parçacığından; niyete yazılmaz ki dışarıdan ya da yeniden başlatmada kamera açılmasın. */
        private var pending: Request? = null

        /** Uygulama görünürken çağrılır; ajan kapalıysa ya da servis başlatılamazsa false. */
        fun start(ctx: Context, r: Request): Boolean {
            if (AgentService.state.value.core?.camera == null) return false
            pending = r
            return try {
                ctx.startForegroundService(Intent(ctx, CameraService::class.java))
                true
            } catch (e: IllegalStateException) { // arka plandan başlatılamaz (Android 12+)
                Log.w(TAG, "servis başlatılamadı (${e.javaClass.simpleName})")
                pending = null
                false
            }
        }
    }
}
