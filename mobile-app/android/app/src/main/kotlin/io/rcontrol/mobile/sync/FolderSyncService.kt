package io.rcontrol.mobile.sync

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
import io.rcontrol.agent.sync.SyncProgress
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import kotlin.concurrent.thread

/** **Şimdi eşitle**: uygulama kapansa da süren, bildiriminden durdurulan ön plan servisi (ADR-0095). */
class FolderSyncService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var working = false
    private var shownAt = 0L
    private val wake by lazy {
        getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "rcontrol:sync").apply { setReferenceCounted(false) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, notification(null), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        if (intent?.action == ACTION_STOP) {
            FolderSync.cancel()
            if (!working) stopSelf()
            return START_NOT_STICKY
        }
        val id = intent?.getStringExtra(ID)
        if (id == null || working) {
            if (!working) stopSelf()
            return START_NOT_STICKY
        }
        working = true
        wake.acquire(6 * 60 * 60 * 1000L)
        thread(name = "folder-sync-now") {
            try {
                FolderSync.cancel() // süren kendiliğinden eşitleme bekletmesin
                for (i in 0 until 100) { // en çok 10 sn
                    if (FolderSync.run(this, id, intent.getBooleanExtra(MASS, false), onProgress = ::show) != null) break
                    if (FolderSync.store(this).get(id) == null) break
                    Thread.sleep(100)
                }
            } finally {
                main.post(::stopSelf)
            }
        }
        return START_NOT_STICKY
    }

    /** Android 15+: günlük dataSync süresi doldu. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        FolderSync.cancel()
        stopSelf()
    }

    override fun onDestroy() {
        if (wake.isHeld) wake.release()
        super.onDestroy()
    }

    private fun show(p: SyncProgress) {
        val now = System.currentTimeMillis()
        if (p.finished || now - shownAt < 700) return
        shownAt = now
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(p))
    }

    private fun notification(p: SyncProgress?): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.sync_channel), NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, FolderSyncService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(localized(R.string.sync_title))
            .apply {
                if (p != null && p.total > 0) {
                    setContentText(localized(R.string.backup_progress, p.done, p.total))
                    setProgress(p.total, p.done, false)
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

    companion object {
        private const val CHANNEL = "folder_sync"
        private const val NOTIFICATION_ID = 47814
        private const val ACTION_STOP = "io.rcontrol.mobile.SYNC_STOP"
        private const val ID = "id"
        private const val MASS = "mass"

        fun start(ctx: Context, id: String, mass: Boolean): Boolean = try {
            ctx.startForegroundService(Intent(ctx, FolderSyncService::class.java).putExtra(ID, id).putExtra(MASS, mass))
            true
        } catch (e: IllegalStateException) { // arka plandan başlatılamaz
            Log.w("FolderSync", "servis başlatılamadı", e)
            false
        }
    }
}
