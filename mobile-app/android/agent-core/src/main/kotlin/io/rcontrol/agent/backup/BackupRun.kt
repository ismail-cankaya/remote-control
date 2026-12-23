package io.rcontrol.agent.backup

import java.io.FileNotFoundException
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.net.URL
import java.net.URLConnection

/** Yedeklenenlerin kaydı (cihaz başına). */
interface BackupLog {
    fun contains(deviceId: String, key: String): Boolean
    fun add(deviceId: String, item: BackupItem, path: String)
}

data class BackupProgress(
    val total: Int,
    val done: Int = 0,
    val failed: Int = 0,
    val name: String = "",
    /** Süren dosyanın gönderilen kısmı, 0–1. */
    val fraction: Double = 0.0,
    val finished: Boolean = false,
    /** Bütün işi durduran neden: connection, unpaired, forbidden, folder, no_space, cancelled. */
    val error: String? = null,
)

/**
 * Seçilenleri sırayla yedekler. Tek dosyanın sorunu diğerlerini durdurmaz; bağlantı koparsa
 * [retryDelaysMs] aralıklarıyla yeniden denenir ve kaldığı yerden sürer.
 */
class BackupRun(
    private val target: BackupTarget,
    private val items: List<BackupItem>,
    private val log: BackupLog,
    private val onProgress: (BackupProgress) -> Unit,
    private val retryDelaysMs: List<Long> = listOf(2_000, 5_000, 15_000),
    reachable: (Pair<String, Int>) -> Boolean = ::canConnect,
    private val connect: (URL) -> URLConnection = URL::openConnection,
) {
    private val picker = AddressPicker(reachable)
    private var address: Pair<String, Int>? = null

    @Volatile
    private var cancelled = false

    @Volatile
    private var uploader: BackupUploader? = null
    private val sleeper = Object()
    private var state = BackupProgress(items.size)

    fun cancel() {
        cancelled = true
        uploader?.cancel()
        synchronized(sleeper) { sleeper.notifyAll() }
    }

    /** Bitene dek çalışır (kendi iş parçacığında çağrılır); son durumu döner. */
    fun run(): BackupProgress {
        publish(state)
        for (item in items) {
            if (cancelled) return finish("cancelled")
            publish(state.copy(name = item.name, fraction = 0.0))
            if (log.contains(target.deviceId, item.key)) {
                publish(state.copy(done = state.done + 1))
                continue
            }
            try {
                val path = withRetries(item) ?: return finish(if (cancelled) "cancelled" else "connection")
                log.add(target.deviceId, item, path)
                publish(state.copy(done = state.done + 1, fraction = 1.0))
            } catch (e: BackupRefused) {
                if (e.code in FATAL) return finish(e.code)
                publish(state.copy(failed = state.failed + 1))
            } catch (_: FileNotFoundException) { // telefondan silinmiş
                publish(state.copy(failed = state.failed + 1))
            } catch (_: SecurityException) { // seçilen fotoğraflara izin geri alınmış
                publish(state.copy(failed = state.failed + 1))
            }
        }
        return finish(null)
    }

    /** Bağlantı gelmezse ya da durdurulursa null. */
    private fun withRetries(item: BackupItem): String? {
        var attempt = 0
        while (!cancelled) {
            val up = uploader ?: picker.pick(target.hosts)?.let {
                address = it
                BackupUploader(target, it, connect)
            }?.also { uploader = it }
            if (cancelled) up?.cancel()
            if (up != null) {
                try {
                    var shown = 0L
                    return up.upload(item) { sent ->
                        val now = System.nanoTime() / 1_000_000
                        if (now - shown >= STEP_MS) {
                            shown = now
                            publish(state.copy(fraction = if (item.size == 0L) 1.0 else sent.toDouble() / item.size))
                        }
                    }
                } catch (e: BackupRefused) {
                    throw e
                } catch (e: FileNotFoundException) {
                    throw e
                } catch (e: IOException) {
                    address?.let { picker.failed(it, e) }
                    uploader = null // başka adresten denensin
                }
            }
            if (cancelled || attempt >= retryDelaysMs.size) return null
            synchronized(sleeper) { if (!cancelled) sleeper.wait(retryDelaysMs[attempt]) }
            attempt++
        }
        return null
    }

    private fun finish(error: String?): BackupProgress {
        publish(state.copy(finished = true, error = error, name = "", fraction = 0.0))
        return state
    }

    private fun publish(s: BackupProgress) {
        state = s
        onProgress(s)
    }

    private companion object {
        /** İlerleme en çok bu aralıkla bildirilir. */
        const val STEP_MS = 200L
        val FATAL = setOf("unpaired", "forbidden", "folder", "no_space")
    }
}

/** Adreste dinleyen var mı; kimlik yükleme sırasında doğrulanır. */
fun canConnect(address: Pair<String, Int>): Boolean = canConnect(address, ::Socket)

fun canConnect(address: Pair<String, Int>, socket: () -> Socket): Boolean = try {
    socket().use { it.connect(InetSocketAddress(address.first, address.second), 3_000) }
    true
} catch (_: IOException) {
    false
}
