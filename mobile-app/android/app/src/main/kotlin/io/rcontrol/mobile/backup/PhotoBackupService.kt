package io.rcontrol.mobile.backup

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.rcontrol.agent.backup.BackupProgress
import io.rcontrol.agent.backup.BackupRun
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import kotlin.concurrent.thread

/**
 * Seçilen fotoğrafları bilgisayara yedekleyen ön plan servisi (ADR-0049): uygulama kapansa da
 * sürer, bildiriminden durdurulur. Token Intent'e yazılmaz.
 */
class PhotoBackupService : Service() {
    private var run: BackupRun? = null
    private var shownAt = 0L
    private val main = Handler(Looper.getMainLooper())
    private val wake by lazy {
        getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "rcontrol:backup").apply { setReferenceCounted(false) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Center.service = this
        startForeground(NOTIFICATION_ID, notification(Center.progress), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        val request = Center.takeRequest()
        when {
            intent?.action == ACTION_STOP -> if (Center.running) Center.cancel() else stopSelf()
            request != null -> begin(request)
            run == null -> stopSelf()
        }
        return START_NOT_STICKY
    }

    /** Android 15+: günlük dataSync süresi doldu. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        run?.cancel()
        stopSelf()
    }

    private fun begin(request: Center.Request) {
        wake.acquire(6 * 60 * 60 * 1000L)
        thread(name = "photo-backup") {
            val db = BackupDb.get(this)
            val device = request.target.deviceId
            val all = PhotoLibrary(this).items(videos = true)
            // Eskiden yeniye: yarıda kesilirse en eskiler güvendedir.
            val items = when {
                request.resume -> db.pending(device).let { left -> all.filter { it.key in left } }
                request.ids != null -> all.filter { it.id in request.ids }
                else -> db.keys(device).let { done -> all.filter { (request.videos || !it.video) && it.key !in done } }
            }.reversed()
            db.setPending(device, items.map { it.key })
            val r = BackupRun(request.target, items, db, { p -> main.post { publish(p) } })
            main.post {
                run = r
                if (Center.cancelled) r.cancel()
            }
            val end = runCatching { r.run() }.getOrElse { e ->
                Log.e("PhotoBackup", "yedekleme durdu", e)
                BackupProgress(items.size, finished = true, error = "connection")
            }
            // Biten yedekte kalan yoktur; okunamayanlar bir daha denenmesin.
            if (end.error == null) db.setPending(device, emptyList())
            main.post {
                publish(end)
                stopSelf()
            }
        }
    }

    private fun publish(p: BackupProgress) {
        Center.update(p)
        val now = System.currentTimeMillis()
        if (p.finished || now - shownAt < 700) return // bildirim hızı sınırlıdır
        shownAt = now
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(p))
    }

    override fun onDestroy() {
        run?.cancel()
        run = null
        if (Center.service === this) Center.service = null
        if (wake.isHeld) wake.release()
        super.onDestroy()
    }

    private fun notification(p: BackupProgress?): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.backup_channel), NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, PhotoBackupService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(localized(R.string.backup_title))
            .apply {
                if (p != null && p.total > 0) {
                    setContentText(localized(R.string.backup_progress, p.done + p.failed, p.total))
                    setProgress(p.total, p.done + p.failed, false)
                } else {
                    setProgress(0, 0, true)
                }
            }
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, localized(R.string.agent_stop), stop).build())
            .build()
    }

    /** Süren yedekleme; yalnız ana iş parçacığından kullanılır. */
    object Center {
        /** [resume]: yarım kalanın kalanı; yoksa [ids], o da null ise yedeklenmemişlerin hepsi. */
        class Request(val target: BackupTarget, val ids: Set<Long>?, val videos: Boolean, val resume: Boolean)

        var service: PhotoBackupService? = null
        var progress: BackupProgress? = null
            private set
        var deviceId: String? = null
            private set
        var cancelled = false
            private set
        var onChange: (() -> Unit)? = null
        private var request: Request? = null
        val running get() = progress?.finished == false

        fun takeRequest() = request.also { request = null }

        fun update(p: BackupProgress) {
            progress = p
            onChange?.invoke()
        }

        /** Süren yedekleme varsa false. */
        fun start(ctx: Context, r: Request): Boolean {
            if (running) return false
            AutoBackupJob.pause() // aynı dosyayı iki yandan göndermesin
            request = r
            deviceId = r.target.deviceId
            cancelled = false
            update(BackupProgress(r.ids?.size ?: 0))
            try {
                ctx.startForegroundService(Intent(ctx, PhotoBackupService::class.java))
            } catch (e: IllegalStateException) { // arka plandan başlatılamaz
                Log.w("PhotoBackup", "servis başlatılamadı", e)
                request = null
                update(BackupProgress(0, finished = true, error = "connection"))
            }
            return true
        }

        fun cancel() {
            cancelled = true
            service?.run?.cancel()
        }
    }

    private companion object {
        const val CHANNEL = "photo_backup"
        const val NOTIFICATION_ID = 47803
        const val ACTION_STOP = "io.rcontrol.mobile.BACKUP_STOP"
    }
}
