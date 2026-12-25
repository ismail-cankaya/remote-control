package io.rcontrol.mobile.sync

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Network
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Log
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.agent.backup.canConnect
import io.rcontrol.agent.sync.LocalFolder
import io.rcontrol.agent.sync.SyncEntry
import io.rcontrol.agent.sync.SyncProgress
import io.rcontrol.agent.sync.SyncRun
import io.rcontrol.agent.sync.SyncState
import io.rcontrol.agent.sync.SyncStore
import io.rcontrol.mobile.KeystoreSealer
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.agent.PermissionWatcher
import io.rcontrol.mobile.backup.AutoBackup
import io.rcontrol.mobile.localized
import java.io.File
import java.util.UUID
import kotlin.concurrent.thread

/**
 * Klasör eşitleme (ADR-0095): çiftlerin kaydı, tek tek çalıştırılması ve ev ağında zamanlanması.
 * Aynı anda tek çift eşitlenir.
 */
object FolderSync {
    private const val JOB_PERIODIC = 47813
    private const val JOB_NOW = 47814
    private const val JOB_CHANGED = 47815
    private const val CHANNEL = "folder_sync_ask"
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var store: SyncStore? = null

    private val lock = Any()
    private var current: Pair<String, SyncRun>? = null

    /** Süren eşitleme; yalnız ana iş parçacığından. */
    var progress: Pair<String, SyncProgress>? = null
        private set
    var onChange: (() -> Unit)? = null

    fun store(ctx: Context): SyncStore = store ?: synchronized(this) {
        store ?: SyncStore(ctx.noBackupFilesDir.resolve("folder-sync.bin"), KeystoreSealer).also { store = it }
    }

    private fun stateFile(ctx: Context, id: String) = File(ctx.noBackupFilesDir, "folder-sync/$id.json")

    /** Eklenemezse nedeni: access, overlap, whole (depolamanın tamamı seçilmiş). */
    fun add(ctx: Context, target: BackupTarget, local: String): String? {
        if (!PermissionWatcher.allFilesGranted(ctx)) return "access"
        val s = store(ctx)
        if (File(local).parentFile?.let { it.path == "/storage" || it.path == "/storage/emulated" } != false) return "whole"
        if (s.overlaps(target.deviceId, local, target.folder)) return "overlap"
        s.put(SyncEntry(UUID.randomUUID().toString(), target, local))
        return null
    }

    /** Yalnız eşitleme biter; iki yandaki dosyalara dokunulmaz. */
    fun remove(ctx: Context, id: String) {
        store(ctx).remove(id)
        cancel(id)
        stateFile(ctx, id).delete()
        schedule(ctx)
    }

    /** Ev ağında kendiliğinden eşitleme. Açılamazsa `wifi` ya da `away`. */
    fun setAuto(ctx: Context, id: String, on: Boolean): String? {
        val home = if (!on) null else {
            val (_, here) = AutoBackup.wifi(ctx) ?: return "wifi"
            val e = store(ctx).get(id) ?: return null
            if (e.target.hosts.none { here.contains(it.first) }) return "away"
            here
        }
        store(ctx).update(id) { it.copy(home = home) }
        schedule(ctx)
        return null
    }

    /** Karşı yandaki silmeler geri alınır: kayıt unutulunca eksik dosyalar yeniden kopyalanır. */
    fun forget(ctx: Context, id: String) {
        stateFile(ctx, id).delete()
    }

    fun sync(ctx: Context, paired: List<BackupTarget>) {
        store(ctx).sync(paired)
        schedule(ctx)
    }

    fun cancel(id: String? = null) = synchronized(lock) {
        current?.takeIf { id == null || it.first == id }?.second?.cancel()
        Unit
    }

    /**
     * Çifti bitene dek eşitler (arka iş parçacığında). [network] verilirse yalnız o ağdan. Başka bir
     * eşitleme sürüyorsa ya da çift silinmişse null.
     */
    fun run(ctx: Context, id: String, mass: Boolean, network: Network? = null, onProgress: (SyncProgress) -> Unit = {}): SyncProgress? {
        val app = ctx.applicationContext
        val e = store(app).get(id) ?: return null
        val access = PermissionWatcher.allFilesGranted(app)
        var publishedAt = 0L
        val publish = { p: SyncProgress ->
            val now = System.nanoTime() / 1_000_000
            if (p.finished || now - publishedAt >= 150) {
                publishedAt = now
                main.post {
                    progress = id to p
                    onChange?.invoke()
                    onProgress(p)
                }
            }
        }
        val target = if (network == null) e.target else e.target.copy(hosts = e.target.hosts.filter { e.home?.contains(it.first) == true })
        val run = SyncRun(
            target, LocalFolder(File(e.local)), SyncState(stateFile(app, id)), mass, {
                if (!it.finished) publish(it)
            },
            onLocalChange = { MediaScannerConnection.scanFile(app, arrayOf(it.path), null, null) },
            retryDelaysMs = if (network == null) listOf(2_000, 5_000, 15_000) else listOf(2_000),
            reachable = { if (network == null) canConnect(it) else canConnect(it) { network.socketFactory.createSocket() } },
            connect = { if (network == null) it.openConnection() else network.openConnection(it) },
        )
        synchronized(lock) {
            if (current != null) return null
            current = id to run
        }
        val end = try {
            if (!access) SyncProgress(finished = true, error = "access") else run.run()
        } catch (x: Exception) { // tek hata servisi düşürmesin
            Log.e("FolderSync", "eşitlenemedi", x)
            SyncProgress(finished = true, error = "failed")
        } finally {
            synchronized(lock) { current = null }
        }
        // Evde bilgisayar kapalıyken her çeyrek saatte hata yazılmaz; son sonuç kalır.
        if (network == null || end.error != "connection" && end.error != "cancelled") {
            store(app).update(id) { it.finished(end, System.currentTimeMillis()) }
        }
        if (network != null && end.error == "mass_delete" && e.lastError != "mass_delete") ask(app, e, end.ask)
        publish(end)
        return end
    }

    /** Ev ağında kendiliğinden eşitlenenler. */
    fun runAuto(ctx: Context, stopped: () -> Boolean = { false }) {
        val auto = store(ctx).list().filter { it.home != null && it.lastError != "unpaired" && it.lastError != "mass_delete" }
        if (auto.isEmpty()) return
        val (network, here) = AutoBackup.wifi(ctx) ?: return
        for (e in auto) if (!stopped() && e.home == here) run(ctx, e.id, mass = false, network = network)
    }

    /** Uygulama önplandayken: arada bir bakılır. */
    fun runAutoInBackground(ctx: Context) {
        if (progress?.second?.finished == false) return
        thread(name = "folder-sync-auto") { runCatching { runAuto(ctx) }.onFailure { Log.w("FolderSync", "eşitlenemedi", it) } }
    }

    fun schedule(ctx: Context) {
        val jobs = ctx.getSystemService(JobScheduler::class.java)
        if (store(ctx).list().none { it.home != null }) {
            for (id in listOf(JOB_PERIODIC, JOB_NOW, JOB_CHANGED)) jobs.cancel(id)
            return
        }
        if (jobs.getPendingJob(JOB_PERIODIC) == null) {
            jobs.schedule(job(ctx, JOB_PERIODIC).setPeriodic(15 * 60 * 1000L).setRequiresBatteryNotLow(true).setPersisted(true).build())
        }
        watch(ctx)
        if (!FolderSyncJob.running) jobs.schedule(job(ctx, JOB_NOW).build())
    }

    /** Telefonda dosya değişince; her çalışmadan sonra yeniden kurulmalıdır. */
    fun watch(ctx: Context) {
        val files = JobInfo.TriggerContentUri(
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL), JobInfo.TriggerContentUri.FLAG_NOTIFY_FOR_DESCENDANTS,
        )
        ctx.getSystemService(JobScheduler::class.java).schedule(
            job(ctx, JOB_CHANGED).addTriggerContentUri(files).setTriggerContentUpdateDelay(10_000).setTriggerContentMaxDelay(120_000).build(),
        )
    }

    fun isWatch(id: Int) = id == JOB_CHANGED

    private fun job(ctx: Context, id: Int) = JobInfo.Builder(id, ComponentName(ctx, FolderSyncJob::class.java))
        .setRequiredNetworkType(JobInfo.NETWORK_TYPE_UNMETERED)

    /** Toplu silme kendiliğinden uygulanmaz; karar kullanıcınındır. */
    private fun ask(ctx: Context, e: SyncEntry, count: Int) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, ctx.localized(R.string.sync_channel), NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        nm.notify(
            e.id.hashCode(),
            Notification.Builder(ctx, CHANNEL).setSmallIcon(R.drawable.ic_stat_agent)
                .setContentTitle(ctx.localized(R.string.sync_paused))
                .setContentText(ctx.localized(R.string.sync_ask, File(e.local).name, count))
                .setContentIntent(open).setAutoCancel(true).build(),
        )
    }
}

/** Ev ağında kendiliğinden eşitleme. Sistem durdurursa sonra kaldığı yerden sürer. */
class FolderSyncJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        val again = FolderSync.isWatch(params.jobId)
        synchronized(lock) {
            if (busy) {
                if (again) FolderSync.watch(this)
                return false
            }
            busy = true
            stopped = false
        }
        thread(name = "folder-sync") {
            try {
                FolderSync.runAuto(this) { stopped }
            } catch (e: Exception) {
                Log.w("FolderSync", "eşitlenemedi", e)
            } finally {
                synchronized(lock) { busy = false }
                jobFinished(params, false)
                if (again) FolderSync.watch(this)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        stopped = true
        FolderSync.cancel()
        // İzleyen iş kendini yeniden kurar.
        return !FolderSync.isWatch(params.jobId)
    }

    companion object {
        private val lock = Any()
        private var busy = false
        val running get() = synchronized(lock) { busy }

        @Volatile
        private var stopped = false
    }
}
