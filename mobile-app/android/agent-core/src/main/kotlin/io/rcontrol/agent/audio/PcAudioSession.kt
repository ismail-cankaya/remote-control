package io.rcontrol.agent.audio

import java.io.IOException
import java.net.Socket
import java.security.cert.CertificateException
import javax.net.ssl.SSLHandshakeException
import kotlin.concurrent.thread

/** Dinlemenin durumu; [Failed] ve [Stopped] sondur. */
sealed interface PcAudioStatus {
    /** Bağlanılıyor ya da PC'de izin bekleniyor. */
    data object Connecting : PcAudioStatus
    data object Playing : PcAudioStatus
    data object Reconnecting : PcAudioStatus
    data object Stopped : PcAudioStatus

    /** [code]: denied, unsupported, busy, no_session, unpaired, pin, connection. */
    data class Failed(val code: String) : PcAudioStatus
}

/** Sesi çalan taraf (Android `AudioTrack`). [write] ses çalındıkça döner. */
interface PcmSink {
    fun write(chunk: ByteArray)
    fun close()
}

/**
 * Bilgisayarın sesini dinler: bağlanır, kuyruğa alır, [sink]'e yazar. Çalarken kopan bağlantı
 * artan aralıklarla yeniden denenir; PC'nin reddettiği istek yeniden denenmez (soru yinelenmesin).
 */
class PcAudioSession(
    private val target: PcAudioTarget,
    private val bufferMs: Int,
    private val sink: (PcmFormat) -> PcmSink,
    private val onStatus: (PcAudioStatus) -> Unit,
    private val retryDelaysMs: List<Long> = listOf(500, 1_000, 2_000, 4_000, 8_000, 15_000),
) {
    @Volatile
    private var stopped = false

    @Volatile
    private var socket: Socket? = null
    private val sleeper = Object()
    private var worker: Thread? = null

    fun start() {
        check(worker == null)
        worker = thread(name = "pc-audio", isDaemon = true) { run() }
    }

    fun stop() {
        stopped = true
        runCatching { socket?.close() }
        synchronized(sleeper) { sleeper.notifyAll() }
    }

    private fun run() {
        var attempt = 0
        var played = false
        onStatus(PcAudioStatus.Connecting)
        while (!stopped) {
            val failure = try {
                val feed = PcAudioFeed.open(target) {
                    socket = it
                    if (stopped) it.close()
                }
                feed.use {
                    if (!stopped) {
                        played = true
                        attempt = 0
                        onStatus(PcAudioStatus.Playing)
                        play(it)
                    }
                }
                "connection"
            } catch (e: PcAudioRefused) {
                when (e.status) {
                    401 -> "unpaired"
                    403 -> "denied"
                    404 -> "unsupported"
                    429 -> "busy"
                    503 -> "no_session"
                    else -> "connection"
                }
            } catch (e: SSLHandshakeException) {
                if (generateSequence<Throwable>(e) { it.cause }.any { it is CertificateException }) "pin" else "connection"
            } catch (_: IOException) {
                "connection"
            }
            if (stopped) break
            val retry = failure == "connection" || failure == "no_session" && played
            if (!retry || !played || attempt >= retryDelaysMs.size) {
                onStatus(PcAudioStatus.Failed(failure))
                return
            }
            onStatus(PcAudioStatus.Reconnecting)
            pause(retryDelaysMs[attempt++])
        }
        onStatus(PcAudioStatus.Stopped)
    }

    private fun pause(ms: Long) {
        val until = System.nanoTime() + ms * 1_000_000
        synchronized(sleeper) {
            while (!stopped) {
                val left = (until - System.nanoTime()) / 1_000_000
                if (left <= 0) break
                sleeper.wait(left)
            }
        }
    }

    /** Akış bitene dek okur; çalma ayrı iş parçacığındadır. */
    private fun play(feed: PcAudioFeed) {
        val f = feed.format
        val queue = PcmQueue(bufferMs * f.bytesPerMs, (bufferMs * 2 + 150) * f.bytesPerMs)
        val out = sink(f)
        val player = thread(name = "pc-audio-play", isDaemon = true) {
            try {
                while (true) out.write(queue.take() ?: break)
            } catch (_: RuntimeException) {
                runCatching { feed.close() } // ses aygıtı kapandı: bağlantı da bitsin
            }
        }
        try {
            val buf = ByteArray(8 * 1024)
            var rest = ByteArray(0) // yarım kalan örnek
            while (!stopped) {
                val n = feed.read(buf)
                if (n < 0) return
                val data = rest + buf.copyOf(n)
                val whole = data.size - data.size % f.frameBytes
                queue.put(data.copyOf(whole))
                rest = data.copyOfRange(whole, data.size)
            }
        } finally {
            queue.close()
            player.join(1_000)
            out.close()
        }
    }
}
