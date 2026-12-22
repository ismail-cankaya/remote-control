package io.rcontrol.agent.backup

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpsConfigurator
import com.sun.net.httpserver.HttpsServer
import io.rcontrol.agent.identity.FileKeyMaterial
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.ByteArrayInputStream
import java.net.InetSocketAddress
import java.net.URLDecoder
import java.nio.file.Path
import java.time.Instant
import java.time.ZoneOffset
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import javax.net.ssl.SSLContext

/** `/files/upload`'ın yedeklemenin kullandığı kısmı. */
class BackupTest {
    @TempDir
    lateinit var dir: Path

    private class Stored(val data: ByteArray, val modified: Long)

    private val files = ConcurrentHashMap<String, Stored>()
    private val parts = ConcurrentHashMap<String, ByteArray>()
    private val puts = AtomicInteger()
    private var hook: ((HttpExchange, Map<String, String>) -> Boolean)? = null
    private lateinit var server: HttpsServer
    private lateinit var target: BackupTarget
    private val taken = Instant.parse("2026-12-05T12:00:00Z").toEpochMilli()

    private val log = object : BackupLog {
        val keys = mutableMapOf<String, String>()
        override fun contains(deviceId: String, key: String) = "$deviceId/$key" in keys
        override fun add(deviceId: String, item: BackupItem, path: String) {
            keys["$deviceId/${item.key}"] = path
        }
    }

    @BeforeEach
    fun start() {
        val key = FileKeyMaterial.loadOrCreate(dir, "pc")
        val ctx = SSLContext.getInstance("TLS").apply { init(key.keyManagers, null, null) }
        server = HttpsServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.httpsConfigurator = HttpsConfigurator(ctx)
        server.executor = Executors.newCachedThreadPool()
        server.createContext("/files/upload", ::handle)
        server.start()
        target = BackupTarget(
            "pc", listOf("127.0.0.1" to server.address.port),
            key.fingerprint.joinToString("") { "%02x".format(it) }, "tok", "C:\\Yedek",
        )
    }

    @AfterEach
    fun stop() = server.stop(0)

    private fun handle(x: HttpExchange) = x.use {
        val q = x.requestURI.rawQuery.split('&').associate {
            it.substringBefore('=') to URLDecoder.decode(it.substringAfter('='), "UTF-8")
        }
        if (hook?.invoke(x, q) == true) return
        assertEquals("Bearer tok", x.requestHeaders.getFirst("Authorization"))
        assertEquals("1", q["parents"])
        val path = q.getValue("path")
        val old = files[path]
        if (old != null) {
            x.responseHeaders.add("Existing-Size", "${old.data.size}")
            x.responseHeaders.add("Existing-Modified", "${old.modified}")
            x.sendResponseHeaders(409, -1)
        } else if (x.requestMethod == "HEAD") {
            x.responseHeaders.add("Upload-Offset", "${parts[path]?.size ?: 0}")
            x.sendResponseHeaders(200, -1)
        } else {
            puts.incrementAndGet()
            val start = x.requestHeaders.getFirst("Content-Range")?.removePrefix("bytes ")?.substringBefore('-')?.toInt() ?: 0
            val body = (parts[path]?.copyOf(start) ?: ByteArray(0)) + x.requestBody.readBytes()
            assertEquals(q.getValue("size").toInt(), body.size)
            files[path] = Stored(body, q.getValue("modified").toLong())
            x.sendResponseHeaders(201, -1)
        }
    }

    private fun item(name: String, data: ByteArray, at: Long = taken) =
        BackupItem(1, name, data.size.toLong(), at, false) { ByteArrayInputStream(data) }

    private fun run(vararg items: BackupItem, retries: List<Long> = listOf(10, 10)) =
        BackupRun(target, items.toList(), log, {}, retries).run()

    @Test
    fun `yukler, yineleneni gondermez, ayni adli farkli dosyaya baska ad verir`() {
        val a = item("IMG.jpg", ByteArray(200_000) { it.toByte() })
        val b = item("IMG.jpg", byteArrayOf(9))
        assertEquals(BackupProgress(2, done = 2, finished = true), run(a, b))
        assertEquals(setOf("C:\\Yedek\\2026-12\\IMG.jpg", "C:\\Yedek\\2026-12\\IMG (1).jpg"), files.keys.toSet())
        assertEquals(taken, files.getValue("C:\\Yedek\\2026-12\\IMG.jpg").modified)
        run(a, b) // kayıtta var: sunucuya gitmez
        log.keys.clear()
        run(a, b) // kayıt silinmiş: bilgisayardaki aynı dosya tanınır
        assertEquals(2, puts.get())
        assertEquals(2, files.size)
    }

    @Test
    fun `yarim kalan kaldigi yerden surer`() {
        val data = ByteArray(300_000) { (it / 7).toByte() }
        parts["C:\\Yedek\\2026-12\\v.jpg"] = data.copyOf(100_000)
        var offset = -1L
        val seen = mutableListOf<Double>()
        hook = { x, _ ->
            x.requestHeaders.getFirst("Content-Range")?.let { offset = it.removePrefix("bytes ").substringBefore('-').toLong() }
            false
        }
        BackupRun(target, listOf(item("v.jpg", data)), log, { seen += it.fraction }).run()
        assertEquals(100_000L, offset)
        assertArrayEquals(data, files.getValue("C:\\Yedek\\2026-12\\v.jpg").data)
        assertTrue(seen.last() == 0.0 && 1.0 in seen)
    }

    @Test
    fun `gecici hata yeniden denenir, kalici ret durdurur`() {
        val left = AtomicInteger(2)
        hook = { x, _ -> (left.getAndDecrement() > 0).also { if (it) x.sendResponseHeaders(503, -1) } }
        assertEquals(1, run(item("a.jpg", byteArrayOf(1))).done)
        for ((code, want) in mapOf(401 to "unpaired", 403 to "forbidden", 404 to "folder", 507 to "no_space")) {
            hook = { x, _ -> x.sendResponseHeaders(code, -1); true }
            assertEquals(want, run(item("$code.jpg", byteArrayOf(1)), item("x.jpg", byteArrayOf(2))).error)
        }
        hook = { x, _ -> x.sendResponseHeaders(503, -1); true }
        assertEquals("connection", run(item("b.jpg", byteArrayOf(1))).error)
    }

    @Test
    fun `okunamayan dosya digerlerini durdurmaz`() {
        val gone = BackupItem(2, "yok.jpg", 5, taken) { throw java.io.FileNotFoundException() }
        val short = BackupItem(3, "kisa.jpg", 50, taken) { ByteArrayInputStream(ByteArray(3)) }
        val p = run(gone, short, item("var.jpg", byteArrayOf(1)))
        assertEquals(BackupProgress(3, done = 1, failed = 2, finished = true), p)
    }

    @Test
    fun `yanlis parmak izinde token gonderilmez`() {
        var asked = false
        hook = { _, _ -> asked = true; false }
        target = target.copy(fingerprint = "00".repeat(32))
        assertEquals("connection", run(item("a.jpg", byteArrayOf(1))).error)
        assertEquals(false, asked)
    }

    @Test
    fun `durdurulur`() {
        lateinit var r: BackupRun
        r = BackupRun(target, listOf(item("a.jpg", byteArrayOf(1)), item("b.jpg", byteArrayOf(2))), log, { if (it.done == 1) r.cancel() })
        assertEquals("cancelled", r.run().error)
        assertEquals(1, files.size)
    }

    @Test
    fun `dosya adlari`() {
        assertEquals("a_b_c.jpg", windowsFileName("a:b?c.jpg"))
        assertEquals("_CON.jpg", windowsFileName("CON.jpg"))
        assertEquals("_com1", windowsFileName("com1"))
        assertEquals("dosya", windowsFileName(" . "))
        assertTrue(windowsFileName("x".repeat(300) + ".jpeg").let { it.length < 180 && it.endsWith(".jpeg") })
        val i = item("IMG", byteArrayOf())
        assertEquals("D:\\2026-12\\IMG (2)", backupPath("D:\\", i, 2, ZoneOffset.UTC))
    }

    @Test
    fun `shared files go straight into the folder`() {
        val items = listOf(BackupItem(0, "rapor.pdf", 3, taken) { ByteArrayInputStream(byteArrayOf(1, 2, 3)) })
        val end = BackupRun(target.copy(folder = "C:\\İndirilenler", monthly = false), items, log, {}).run()
        assertEquals(1, end.done)
        assertEquals(setOf("C:\\İndirilenler\\rapor.pdf"), files.keys.toSet())
    }
}
