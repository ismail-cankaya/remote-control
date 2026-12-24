package io.rcontrol.mobile.share

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.rcontrol.agent.backup.BackupItem
import io.rcontrol.agent.backup.BackupLog
import io.rcontrol.agent.backup.BackupProgress
import io.rcontrol.agent.backup.BackupRun
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import java.util.concurrent.Executors

/**
 * Paylaşılan dosyaları bilgisayara gönderen ön plan servisi (ADR-0052). Paylaşma penceresi
 * kapansa da sürer; art arda paylaşılanlar sırayla gider. Token Intent'e yazılmaz.
 */
class ShareService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private var left = 0
    private var shownAt = 0L

    /** Bu numaraya kadarki işler durduruldu. */
    @Volatile
    private var stopped = 0
    private var last = 0
    private var destroyed = false

    @Volatile
    private var run: BackupRun? = null
    private val wake by lazy {
        getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "rcontrol:share").apply { setReferenceCounted(false) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(PROGRESS_ID, progress(null, null), ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        if (intent?.action == ACTION_STOP) cancelAll()
        val job = intent?.getIntExtra(EXTRA_JOB, 0)?.let { Center.take(it) }
        if (job != null) {
            left++
            last = job.id
            wake.acquire(6 * 60 * 60 * 1000L)
            work.execute { send(job) }
        } else if (left == 0) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    /** Android 15+: günlük dataSync süresi doldu. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        cancelAll()
        stopSelf()
    }

    private fun cancelAll() {
        stopped = last
        run?.cancel()
    }

    private fun send(job: Job) {
        var end = BackupProgress(job.uris.size, finished = true, error = "cancelled")
        try {
            if (job.id > stopped) {
                val files = SharedFiles(this)
                val items = job.uris.mapNotNull { u -> runCatching { files.item(u) }.getOrNull() }
                val unreadable = job.uris.size - items.size
                val r = BackupRun(job.target, items, NoLog, { p -> main.post { publish(job, p.with(unreadable)) } })
                run = r
                if (job.id <= stopped) r.cancel()
                end = r.run().with(unreadable)
            }
        } catch (e: Exception) {
            Log.w("Share", "gönderilemedi", e)
            end = end.copy(error = "connection")
        } finally {
            run = null
            SharedFiles.clean(this)
        }
        main.post { finish(job, end) }
    }

    private fun BackupProgress.with(unreadable: Int) = copy(total = total + unreadable, failed = failed + unreadable)

    private fun publish(job: Job, p: BackupProgress) {
        if (p.finished || destroyed) return // sonucu [finish] bildirir
        Center.report(job.id, p)
        val now = System.currentTimeMillis()
        if (now - shownAt < 700) return // bildirim hızı sınırlıdır
        shownAt = now
        getSystemService(NotificationManager::class.java).notify(PROGRESS_ID, progress(job, p))
    }

    private fun finish(job: Job, p: BackupProgress) {
        Center.report(job.id, p)
        val text = when {
            p.error == "cancelled" -> null // kullanıcı kendisi durdurdu
            p.error != null -> localized(R.string.share_failed, job.pc)
            p.failed > 0 -> localized(R.string.share_partly, p.done, p.failed)
            else -> localized(R.string.share_done, job.pc)
        }
        if (text != null) {
            getSystemService(NotificationManager::class.java).notify(
                RESULT_ID, base().setContentTitle(text).setContentText(job.names).setAutoCancel(true).build(),
            )
        }
        if (--left == 0) stopSelf()
    }

    override fun onDestroy() {
        destroyed = true
        cancelAll()
        work.shutdown()
        if (wake.isHeld) wake.release()
        super.onDestroy()
    }

    private fun base(): Notification.Builder {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.share_channel), NotificationManager.IMPORTANCE_LOW),
        )
        return Notification.Builder(this, CHANNEL).setSmallIcon(R.drawable.ic_stat_agent).setContentIntent(
            PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE),
        )
    }

    private fun progress(job: Job?, p: BackupProgress?): Notification {
        val stop = PendingIntent.getService(
            this, 1, Intent(this, ShareService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return base().setContentTitle(job?.let { localized(R.string.share_title, it.pc) } ?: localized(R.string.share_channel))
            .setContentText(p?.name)
            .apply {
                if (p == null || p.total == 0) setProgress(0, 0, true)
                else setProgress(1000, ((p.done + p.failed + p.fraction) * 1000 / p.total).toInt(), false)
            }
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(Notification.Action.Builder(null, localized(R.string.agent_stop), stop).build())
            .build()
    }

    /** [names] bildirimde görünür. */
    class Job(val id: Int, val target: BackupTarget, val pc: String, val uris: List<Uri>, val names: String)

    /** Gönderilen kaydedilmez. */
    private object NoLog : BackupLog {
        override fun contains(deviceId: String, key: String) = false
        override fun add(deviceId: String, item: BackupItem, path: String) = Unit
    }

    /** Pencere ile servis arası; yalnız ana iş parçacığından kullanılır. */
    object Center {
        private val waiting = HashMap<Int, Job>()
        private val listeners = HashMap<Int, (BackupProgress) -> Unit>()
        private var nextId = 1

        internal fun take(id: Int): Job? = waiting.remove(id)

        internal fun report(id: Int, p: BackupProgress) {
            listeners[id]?.invoke(p)
            if (p.finished) listeners.remove(id)
        }

        fun forget(id: Int) {
            listeners.remove(id)
        }

        /** İşin numarasını döner. Dosyaların okuma izni servise geçer: pencere kapanınca da sürer. */
        fun start(
            ctx: Context, target: BackupTarget, pc: String, uris: List<Uri>, names: String, onProgress: (BackupProgress) -> Unit,
        ): Int {
            val id = nextId++
            val clip = ClipData.newRawUri(null, uris.first())
            uris.drop(1).forEach { clip.addItem(ClipData.Item(it)) }
            val intent = Intent(ctx, ShareService::class.java).putExtra(EXTRA_JOB, id)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            intent.clipData = clip
            waiting[id] = Job(id, target, pc, uris, names)
            listeners[id] = onProgress
            try {
                ctx.startForegroundService(intent)
            } catch (e: RuntimeException) { // izin devredilemedi ya da arka plandayız
                waiting.remove(id)
                listeners.remove(id)
                throw e
            }
            return id
        }
    }

    private companion object {
        const val CHANNEL = "share_files"
        const val PROGRESS_ID = 47805
        const val RESULT_ID = 47806
        const val EXTRA_JOB = "job"
        const val ACTION_STOP = "io.rcontrol.mobile.SHARE_STOP"
    }
}
