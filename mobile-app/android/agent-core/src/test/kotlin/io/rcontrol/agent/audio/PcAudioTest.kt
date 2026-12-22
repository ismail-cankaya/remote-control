package io.rcontrol.agent.audio

import io.rcontrol.agent.identity.FileKeyMaterial
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.OutputStream
import java.nio.file.Path
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLServerSocket
import javax.net.ssl.SSLSocket
import kotlin.concurrent.thread

class PcAudioTest {
    @TempDir
    lateinit var dir: Path

    private val key by lazy { FileKeyMaterial.loadOrCreate(dir, "pc") }
    private var server: SSLServerSocket? = null
    private val requests = CopyOnWriteArrayList<String>()

    @AfterEach
    fun close() {
        server?.close()
    }

    /** Her bağlantıya sırayla bir betik; betik bitince bağlantı kapanır. */
    private fun serve(vararg scripts: (OutputStream) -> Unit): PcAudioTarget {
        val ctx = SSLContext.getInstance("TLS").apply { init(key.keyManagers, null, null) }
        val s = ctx.serverSocketFactory.createServerSocket(0) as SSLServerSocket
        server = s
        thread(isDaemon = true) {
            for (script in scripts) {
                val c = runCatching { s.accept() as SSLSocket }.getOrNull() ?: return@thread
                runCatching {
                    c.use {
                        val head = StringBuilder()
                        val input = it.inputStream
                        while (!head.endsWith("\r\n\r\n")) head.append(input.read().also { b -> check(b >= 0) }.toChar())
                        requests.add(head.toString())
                        script(it.outputStream)
                        it.outputStream.flush()
                    }
                }
            }
        }
        return PcAudioTarget("127.0.0.1", s.localPort, key.fingerprint.joinToString("") { "%02x".format(it) }, "tok")
    }

    private fun ok(body: ByteArray): (OutputStream) -> Unit = {
        it.write("HTTP/1.0 200 OK\r\nAudio-Format: s16le;rate=48000;channels=2\r\n\r\n".toByteArray())
        it.write(body)
    }

    private fun status(code: Int): (OutputStream) -> Unit = { it.write("HTTP/1.0 $code X\r\n\r\n".toByteArray()) }

    private class Sink : PcmSink {
        val got = LinkedBlockingQueue<Byte>()
        val closed = CountDownLatch(1)
        override fun write(chunk: ByteArray) = chunk.forEach { got.add(it) }
        override fun close() = closed.countDown()
    }

    private class Run(target: PcAudioTarget, bufferMs: Int = 1, retries: List<Long> = listOf(10)) {
        val sinks = CopyOnWriteArrayList<Sink>()
        val statuses = CopyOnWriteArrayList<PcAudioStatus>()
        val ended = CountDownLatch(1)
        val session = PcAudioSession(target, bufferMs, { Sink().also(sinks::add) }, {
            statuses.add(it)
            if (it is PcAudioStatus.Failed || it == PcAudioStatus.Stopped) ended.countDown()
        }, retries).also { it.start() }

        fun awaitEnd() = assertTrue(ended.await(10, TimeUnit.SECONDS), "bitmedi: $statuses")
    }

    @Test
    fun `format basligi`() {
        assertEquals(PcmFormat(48000, 2), PcmFormat.parse("s16le;rate=48000;channels=2"))
        assertEquals(192, PcmFormat(48000, 2).bytesPerMs)
        for (bad in listOf(null, "", "mp3", "s16le;rate=48000", "s16le;rate=1;channels=2", "s16le;rate=48000;channels=6")) {
            assertNull(PcmFormat.parse(bad), bad)
        }
    }

    @Test
    fun `akis calinir ve kopunca yeniden baglanilir`() {
        val r = Run(serve(ok(ByteArray(4000) { 1 }), ok(ByteArray(4000) { 2 }), status(403)))
        r.awaitEnd()
        assertEquals(
            listOf(
                PcAudioStatus.Connecting, PcAudioStatus.Playing, PcAudioStatus.Reconnecting,
                PcAudioStatus.Playing, PcAudioStatus.Reconnecting, PcAudioStatus.Failed("denied"),
            ),
            r.statuses.toList(),
        )
        assertEquals(2, r.sinks.size)
        assertTrue(r.sinks.all { it.closed.count == 0L })
        assertTrue(requests[0].startsWith("GET /audio/stream?quality=high HTTP/1.0\r\n"))
        assertTrue("Authorization: Bearer tok\r\n" in requests[0])
    }

    @Test
    fun `reddedilen istek yinelenmez`() {
        for ((code, want) in mapOf(401 to "unpaired", 403 to "denied", 404 to "unsupported", 429 to "busy", 503 to "no_session")) {
            val before = requests.size
            val r = Run(serve(status(code), status(code)))
            r.awaitEnd()
            assertEquals(listOf(PcAudioStatus.Connecting, PcAudioStatus.Failed(want)), r.statuses.toList())
            assertEquals(before + 1, requests.size)
        }
    }

    @Test
    fun `parmak izi tutmazsa token gonderilmez`() {
        val t = serve(ok(ByteArray(0)))
        val r = Run(t.copy(fingerprint = "00".repeat(32)))
        r.awaitEnd()
        assertEquals(PcAudioStatus.Failed("pin"), r.statuses.last())
        assertTrue(requests.isEmpty())
    }

    @Test
    fun `beklerken durdurulur`() {
        val r = Run(serve({ Thread.sleep(30_000) }))
        Thread.sleep(300)
        r.session.stop()
        r.awaitEnd()
        assertEquals(PcAudioStatus.Stopped, r.statuses.last())
    }

    @Test
    fun `kuyruk hedefi bekler, tasinca eskileri atar`() {
        val q = PcmQueue(targetBytes = 4, maxBytes = 8)
        q.put(byteArrayOf(1, 1))
        val taken = LinkedBlockingQueue<ByteArray>()
        val t = thread { taken.add(q.take()!!) }
        assertNull(taken.poll(100, TimeUnit.MILLISECONDS)) // hedef dolmadı
        q.put(byteArrayOf(2, 2))
        assertArrayEquals(byteArrayOf(1, 1), taken.poll(2, TimeUnit.SECONDS))
        t.join()
        for (i in 3..6) q.put(byteArrayOf(i.toByte(), i.toByte())) // 10 bayt: hedefe iner
        assertArrayEquals(byteArrayOf(5, 5), q.take())
        assertArrayEquals(byteArrayOf(6, 6), q.take())
        q.close()
        assertNull(q.take())
        assertThrows(IllegalArgumentException::class.java) { PcmQueue(9, 8) }
    }
}
