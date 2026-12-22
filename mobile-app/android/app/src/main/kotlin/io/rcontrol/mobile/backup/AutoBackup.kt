package io.rcontrol.mobile.backup

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import io.rcontrol.agent.backup.AutoBackupEntry
import io.rcontrol.agent.backup.AutoBackupStore
import io.rcontrol.agent.backup.BackupRun
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.agent.backup.HomeNetwork
import io.rcontrol.agent.backup.Sealer
import io.rcontrol.agent.backup.canConnect
import java.net.Inet4Address
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlin.concurrent.thread

/** Ev ağında otomatik yedek (ADR-0049 §7): ayarlar ve zamanlama. Varsayılan kapalı. */
object AutoBackup {
    private const val JOB_PERIODIC = 47811
    private const val JOB_NOW = 47812

    @Volatile
    private var store: AutoBackupStore? = null

    fun store(ctx: Context): AutoBackupStore = store ?: synchronized(this) {
        store ?: AutoBackupStore(ctx.noBackupFilesDir.resolve("auto-backup.bin"), KeystoreSealer).also { store = it }
    }

    fun state(ctx: Context, deviceId: String): Map<String, Any?>? = store(ctx).get(deviceId)?.let {
        mapOf("allFolders" to it.allFolders, "videos" to it.videos, "lastAt" to it.lastAt, "lastDone" to it.lastDone, "lastError" to it.lastError)
    }

    /**
     * Açar ya da açıksa klasör ve seçeneği değiştirir. Açılamazsa nedeni döner: `access` (bütün
     * fotoğraflara izin yok), `wifi` (Wi-Fi'a bağlı değil), `away` (bilgisayar bu ağda değil).
     */
    fun set(ctx: Context, target: BackupTarget, allFolders: Boolean, videos: Boolean): String? {
        val library = PhotoLibrary(ctx)
        if (!library.allowedAll() || videos && !library.videosAllowedAll()) return "access"
        val old = store(ctx).get(target.deviceId)
        val entry = if (old != null) {
            old.copy(target = target, allFolders = allFolders, videos = videos)
        } else {
            val (_, home) = wifi(ctx) ?: return "wifi"
            if (target.hosts.none { home.contains(it.first) }) return "away"
            AutoBackupEntry(target, home, System.currentTimeMillis(), allFolders, videos)
        }
        store(ctx).put(entry)
        schedule(ctx)
        return null
    }

    fun off(ctx: Context, deviceId: String) {
        store(ctx).remove(deviceId)
        schedule(ctx)
    }

    /** Uygulama açılınca ve eşleşmeler değişince: token/adres tazelenir, yeni fotoğraflara bakılır. */
    fun sync(ctx: Context, paired: List<BackupTarget>) {
        store(ctx).sync(paired)
        schedule(ctx)
    }

    private fun schedule(ctx: Context) {
        val jobs = ctx.getSystemService(JobScheduler::class.java)
        if (store(ctx).list().isEmpty()) {
            jobs.cancel(JOB_PERIODIC)
            jobs.cancel(JOB_NOW)
            return
        }
        fun job(id: Int) = JobInfo.Builder(id, ComponentName(ctx, AutoBackupJob::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_UNMETERED)
        if (jobs.getPendingJob(JOB_PERIODIC) == null) {
            jobs.schedule(job(JOB_PERIODIC).setPeriodic(30 * 60 * 1000L).setRequiresBatteryNotLow(true).setPersisted(true).build())
        }
        // Aynı işi yeniden zamanlamak süreni keserdi.
        if (!AutoBackupJob.running) jobs.schedule(job(JOB_NOW).build())
    }

    /** Bağlı olunan Wi-Fi ve ağ kimliği; VPN sayılmaz. Konum izni gerektirmez. */
    fun wifi(ctx: Context): Pair<Network, HomeNetwork>? {
        val cm = ctx.getSystemService(ConnectivityManager::class.java)
        @Suppress("DEPRECATION") // geri çağırmasız anlık liste gerekir
        for (n in cm.allNetworks) {
            val caps = cm.getNetworkCapabilities(n) ?: continue
            if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) continue
            val lp = cm.getLinkProperties(n) ?: continue
            val gateway = lp.routes.firstOrNull { it.isDefaultRoute && it.gateway is Inet4Address }?.gateway ?: continue
            val prefix = lp.linkAddresses.firstOrNull { it.address is Inet4Address }?.prefixLength ?: continue
            return n to HomeNetwork(gateway.hostAddress!!, prefix)
        }
        return null
    }
}

/** Yeni fotoğrafları ev ağında gönderir. Süresi dolarsa sistem durdurur, sonra kaldığı yerden sürer. */
class AutoBackupJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        val mine = Any()
        synchronized(lock) {
            if (owner != null || PhotoBackupService.Center.running) return false // zaten yedekleniyor
            owner = mine
            stopped = false
        }
        thread(name = "auto-backup") {
            try {
                for (e in AutoBackup.store(this).list()) if (!stopped) backup(e)
            } catch (e: Exception) { // tek hata servisi düşürmesin
                Log.w("AutoBackup", "yedeklenemedi", e)
            } finally {
                synchronized(lock) {
                    owner = null
                    run = null
                }
                jobFinished(params, false)
            }
        }
        return true
    }

    /** true: kalanı için sistem işi yeniden zamanlar. */
    override fun onStopJob(params: JobParameters): Boolean {
        pause()
        return true
    }

    private fun backup(e: AutoBackupEntry) {
        val (network, here) = AutoBackup.wifi(this) ?: return
        // Eşleştirme bilgisayardan kaldırılmış: yeni token gelene dek denenmez.
        if (here != e.home || e.lastError == "unpaired") return
        val library = PhotoLibrary(this)
        if (!library.allowedAll()) return record(e, 0, "access")
        val db = BackupDb.get(this)
        val done = db.keys(e.target.deviceId)
        val items = library.items(e.videos, e.since, cameraOnly = !e.allFolders).filter { it.key !in done }.reversed()
        if (items.isEmpty()) return
        val hosts = e.target.hosts.filter { e.home.contains(it.first) }
        val r = BackupRun(
            e.target.copy(hosts = hosts), items, db, {}, listOf(2_000),
            reachable = { canConnect(it) { network.socketFactory.createSocket() } }, connect = network::openConnection,
        )
        synchronized(lock) {
            if (stopped) return
            run = r
        }
        val end = r.run()
        record(e, end.done, end.error ?: if (end.failed > 0) "partly" else null)
    }

    private fun record(e: AutoBackupEntry, done: Int, error: String?) =
        AutoBackup.store(this).update(e.target.deviceId) {
            it.copy(lastAt = System.currentTimeMillis(), lastDone = done, lastError = error)
        }

    companion object {
        private val lock = Any()
        private var owner: Any? = null
        private var run: BackupRun? = null
        val running: Boolean get() = synchronized(lock) { owner != null }

        @Volatile
        private var stopped = false

        /** Süren otomatik yedeği keser; kalanı bir sonraki çalışmada sürer. */
        fun pause() = synchronized(lock) {
            stopped = true
            run?.cancel()
            Unit
        }
    }
}

/** AES-GCM; anahtar Android Keystore'dadır ve telefondan çıkarılamaz. */
private object KeystoreSealer : Sealer {
    private const val ALIAS = "rc-auto-backup"
    private const val IV = 12

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(
                KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build(),
            )
        }.generateKey()
    }

    @Synchronized
    override fun seal(plain: ByteArray): ByteArray {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        return c.iv + c.doFinal(plain)
    }

    @Synchronized
    override fun open(sealed: ByteArray): ByteArray {
        if (sealed.size <= IV) throw GeneralSecurityException("kısa")
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, sealed, 0, IV))
        return c.doFinal(sealed, IV, sealed.size - IV)
    }
}
