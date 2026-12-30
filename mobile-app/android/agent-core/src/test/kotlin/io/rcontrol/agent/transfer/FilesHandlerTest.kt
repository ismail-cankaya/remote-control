package io.rcontrol.agent.transfer

import io.rcontrol.agent.fs.FsOps
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.pairing.JsonFilePairedStore
import io.rcontrol.agent.pairing.PairedClient
import io.rcontrol.agent.server.AgentServer
import io.rcontrol.agent.server.HelloHandler
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.ServerConfig
import io.rcontrol.agent.server.pinnedClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.attribute.FileTime
import java.time.Duration
import java.time.Instant
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

class FilesHandlerTest {
    @TempDir
    lateinit var tmp: Path

    private lateinit var root: Path
    private lateinit var store: JsonFilePairedStore
    private lateinit var server: AgentServer
    private lateinit var client: OkHttpClient
    private lateinit var handler: FilesHandler
    private var port = 0
    private val changed = mutableListOf<Path>()
    private var now = Instant.parse("2026-12-17T10:00:00Z")

    /** begin/close sayacı; açık aktarım sayısı. */
    private val open = AtomicInteger()
    private val begun = AtomicInteger()
    private val activity = object : ActivityTracker {
        override fun begin(): AutoCloseable {
            open.incrementAndGet()
            begun.incrementAndGet()
            return AutoCloseable { open.decrementAndGet() }
        }
    }

    @BeforeEach
    fun setUp() = runBlocking {
        root = tmp.toRealPath().resolve("root").also(Files::createDirectories)
        store = JsonFilePairedStore(tmp.resolve("paired.json"))
        val t = Instant.now()
        store.add(PairedClient("c-1", "PC", "windows", t, t), "tok")
        store.add(PairedClient("c-2", "PC2", "windows", t, t), "tok2")
        val fs = FsOps(listOf(root.resolve("yasak")), { emptyList() }, onChanged = { synchronized(changed) { changed += it } })
        handler = FilesHandler(fs, store, UploadIndex(tmp.resolve("uploads.json")) { now }, activity, now = { now }, previews = { f, max ->
            if (f.toString().endsWith(".jpg")) Preview("$max".toByteArray(), 4000, 3000) else null
        })
        val key = FileKeyMaterial.loadOrCreate(tmp, "x")
        val identity = Identity("dev-1", "Telefonum", appVersion = "0.4.0")
        server = AgentServer(ServerConfig("127.0.0.1", 0), key, HelloHandler({ identity }, { null }), Router { _, _ -> JsonPrimitive(1) }, handler)
        port = server.start()
        client = pinnedClient(key.fingerprint).newBuilder().readTimeout(10, TimeUnit.SECONDS).build()
    }

    @AfterEach
    fun tearDown() = runBlocking { server.stop() }

    private fun url(endpoint: String, vararg q: Pair<String, String>): HttpUrl =
        HttpUrl.Builder().scheme("https").host("127.0.0.1").port(port).addPathSegments(endpoint.removePrefix("/")).apply {
            q.forEach { (k, v) -> addQueryParameter(k, v) }
        }.build()

    private fun req(endpoint: String, vararg q: Pair<String, String>, token: String? = "tok") =
        Request.Builder().url(url(endpoint, *q)).apply { token?.let { header("Authorization", "Bearer $it") } }

    private fun exec(r: Request): Response = client.newCall(r).execute()

    private fun get(path: Path, range: String? = null, ifRange: String? = null, token: String? = "tok"): Response =
        exec(req("/files/download", "path" to path.toString(), token = token).apply {
            range?.let { header("Range", it) }
            ifRange?.let { header("If-Range", it) }
        }.build())

    private fun head(path: Path, overwrite: String? = null): Response =
        exec(req("/files/upload", "path" to path.toString(), *listOfNotNull(overwrite?.let { "overwrite" to it }).toTypedArray()).head().build())

    private fun put(path: Path, size: Long, body: ByteArray, overwrite: Boolean = false, contentRange: String? = null): Response =
        exec(req("/files/upload", "path" to path.toString(), "size" to size.toString(), "overwrite" to if (overwrite) "1" else "0").apply {
            contentRange?.let { header("Content-Range", it) }
        }.put(body.toRequestBody("application/octet-stream".toMediaType())).build())

    private fun errCode(r: Response): String = r.use {
        kotlinx.serialization.json.Json.parseToJsonElement(it.body!!.string()).jsonObject["code"]!!.jsonPrimitive.content
    }

    private fun awaitBalanced() {
        val deadline = System.currentTimeMillis() + 5000
        while (open.get() != 0 && System.currentTimeMillis() < deadline) Thread.sleep(20)
        assertEquals(0, open.get(), "açık aktarım kaldı")
    }

    private val data = ByteArray(100_000) { (it % 251).toByte() }

    @Test
    fun `download full and range`() {
        val f = root.resolve("ğüş dosya.bin").also { Files.write(it, data) }
        get(f).use { r ->
            assertEquals(200, r.code)
            assertArrayEquals(data, r.body!!.bytes())
            assertEquals("bytes", r.header("Accept-Ranges"))
            assertTrue(r.header("ETag")!!.startsWith("\""))
            assertEquals("attachment; filename*=UTF-8''%C4%9F%C3%BC%C5%9F%20dosya.bin", r.header("Content-Disposition"))
        }
        get(f, range = "bytes=1000-").use { r ->
            assertEquals(206, r.code)
            assertEquals("bytes 1000-99999/100000", r.header("Content-Range"))
            assertArrayEquals(data.copyOfRange(1000, data.size), r.body!!.bytes())
        }
        get(f, range = "bytes=10-19").use { r ->
            assertEquals(206, r.code)
            assertArrayEquals(data.copyOfRange(10, 20), r.body!!.bytes())
        }
        get(f, range = "bytes=-5").use { r ->
            assertEquals(206, r.code)
            assertArrayEquals(data.copyOfRange(data.size - 5, data.size), r.body!!.bytes())
        }
        assertEquals("invalid_params", errCode(get(root)))
        assertEquals("not_found", errCode(get(root.resolve("yok"))))
        awaitBalanced()
    }

    @Test
    fun `fotografin kucuk hali`() {
        fun preview(p: Path, vararg q: Pair<String, String>, token: String? = "tok") =
            exec(req("/files/preview", "path" to p.toString(), *q, token = token).build())
        val f = root.resolve("ğ.jpg").also { Files.write(it, data) }
        preview(f).use { r ->
            assertEquals(200, r.code)
            assertEquals("image/jpeg", r.header("Content-Type"))
            assertEquals(listOf("4000", "3000"), listOf(r.header("Image-Width"), r.header("Image-Height")))
            assertEquals("1280", r.body!!.string())
        }
        preview(f, "size" to "300").use { assertEquals("300", it.body!!.string()) }
        preview(f, "size" to "9999").use { assertEquals(400, it.code) }
        preview(f, token = null).use { assertEquals(401, it.code) }
        preview(root.resolve("a.bin").also { Files.write(it, data) }).use { assertEquals(415, it.code) }
        preview(root.resolve("yok.jpg")).use { assertEquals(404, it.code) }
        preview(root).use { assertEquals(400, it.code) }
        preview(root.resolve("yasak/g.jpg")).use { assertEquals(403, it.code) }
        awaitBalanced()
    }

    @Test
    fun `if-range mismatch returns full 200`() {
        val f = root.resolve("a.bin").also { Files.write(it, data) }
        val etag = get(f).use { it.header("ETag")!! }
        get(f, range = "bytes=50-", ifRange = etag).use { assertEquals(206, it.code) }
        get(f, range = "bytes=50-", ifRange = "\"baska\"").use { r ->
            assertEquals(200, r.code)
            assertArrayEquals(data, r.body!!.bytes())
        }
    }

    @Test
    fun `416 out of range`() {
        val f = root.resolve("a.bin").also { Files.write(it, data) }
        get(f, range = "bytes=100000-").use { r ->
            assertEquals(416, r.code)
            assertEquals("bytes */100000", r.header("Content-Range"))
        }
    }

    @Test
    fun `401 without or revoked token`() {
        val f = root.resolve("a.bin").also { Files.write(it, data) }
        get(f, token = null).use { assertEquals(401, it.code) }
        get(f, token = "yanlis").use { assertEquals(401, it.code) }
        store.revoke("c-1")
        get(f).use { assertEquals(401, it.code) }
        assertEquals(0, begun.get())
    }

    @Test
    fun `forbidden path is 403`() {
        Files.createDirectories(root.resolve("yasak"))
        val f = root.resolve("yasak/s.txt").also { Files.writeString(it, "x") }
        assertEquals("permission_denied", errCode(get(f)))
        get(f).use { assertEquals(403, it.code) }
        put(root.resolve("yasak/y.txt"), 1, byteArrayOf(1)).use { assertEquals(403, it.code) }
    }

    @Test
    fun `head returns real partial size`() {
        val target = root.resolve("v.bin")
        head(target).use { assertEquals("0", it.header("Upload-Offset")) }
        put(target, data.size.toLong(), data.copyOf(30_000)).use { r ->
            assertEquals(204, r.code)
            assertEquals("30000", r.header("Upload-Offset"))
        }
        head(target).use { assertEquals("30000", it.header("Upload-Offset")) }
        assertFalse(Files.exists(target))
        // Yarım dosya gizli: medya taraması ve listeler görmez.
        assertTrue(Files.list(root).use { s -> s.allMatch { it.fileName.toString().startsWith(".") } })
    }

    @Test
    fun `put resumes from offset`() {
        val target = root.resolve("v.bin")
        put(target, data.size.toLong(), data.copyOf(40_000)).use { assertEquals(204, it.code) }
        put(target, data.size.toLong(), data.copyOfRange(40_000, data.size), contentRange = "bytes 40000-99999/100000").use { r ->
            assertEquals(201, r.code)
        }
        assertArrayEquals(data, Files.readAllBytes(target))
        head(target).use { assertEquals("0", it.header("Upload-Offset")) }
        synchronized(changed) { assertTrue(changed.contains(target), "$changed") }
        awaitBalanced()
    }

    @Test
    fun `put stale offset → 409`() {
        val target = root.resolve("v.bin")
        put(target, data.size.toLong(), data.copyOf(40_000)).use { assertEquals(204, it.code) }
        put(target, data.size.toLong(), data.copyOfRange(30_000, data.size), contentRange = "bytes 30000-99999/100000").use { r ->
            assertEquals(409, r.code)
            assertEquals("40000", r.header("Upload-Offset"))
        }
    }

    @Test
    fun `head overwrite=0 existing → 409`() {
        val target = root.resolve("var.bin").also { Files.write(it, data) }
        head(target, overwrite = "0").use { assertEquals(409, it.code) }
        head(target, overwrite = "1").use { assertEquals(200, it.code) }
        head(root, overwrite = "1").use { assertEquals(409, it.code) } // klasör
        put(target, 3, byteArrayOf(1, 2, 3)).use { assertEquals(409, it.code) }
        put(target, 3, byteArrayOf(1, 2, 3), overwrite = true).use { assertEquals(201, it.code) }
        assertArrayEquals(byteArrayOf(1, 2, 3), Files.readAllBytes(target))
        put(root.resolve("yok/x.bin"), 1, byteArrayOf(1)).use { assertEquals(404, it.code) }
    }

    /** Gövdesi yavaş akan PUT: aktarım sürerken eşzamanlılık denetlenir. */
    private fun slowPut(target: Path, token: String = "tok", abort: Boolean = false): Pair<Thread, CountDownLatch> {
        val started = CountDownLatch(1)
        val release = CountDownLatch(1)
        val body = object : okhttp3.RequestBody() {
            override fun contentType() = "application/octet-stream".toMediaType()
            override fun contentLength() = 10L
            override fun writeTo(sink: okio.BufferedSink) {
                sink.write(ByteArray(5)); sink.flush()
                started.countDown()
                release.await(10, TimeUnit.SECONDS)
                if (abort) throw java.io.IOException("istemci duraklattı")
                sink.write(ByteArray(5))
            }
        }
        val before = open.get()
        val t = Thread {
            runCatching {
                exec(req("/files/upload", "path" to target.toString(), "size" to "10", "overwrite" to "0", token = token).put(body).build()).close()
            }
        }.apply { start() }
        assertTrue(started.await(5, TimeUnit.SECONDS))
        // Sunucu PUT'u almış olsun.
        val deadline = System.currentTimeMillis() + 5000
        while (open.get() <= before && System.currentTimeMillis() < deadline) Thread.sleep(10)
        return t to release
    }

    @Test
    fun `other client's concurrent upload same target → 409 at once`() {
        val target = root.resolve("ayni.bin")
        val (t, release) = slowPut(target)
        val start = System.currentTimeMillis()
        exec(req("/files/upload", "path" to target.toString(), "overwrite" to "0", token = "tok2").head().build())
            .use { assertEquals(409, it.code) }
        exec(req("/files/upload", "path" to target.toString(), "size" to "10", "overwrite" to "0", token = "tok2")
            .put(ByteArray(10).toRequestBody("application/octet-stream".toMediaType())).build())
            .use { assertEquals(409, it.code) }
        assertTrue(System.currentTimeMillis() - start < 1000, "başka kumanda beklememeli")
        release.countDown()
        t.join(5000)
        assertEquals(10, Files.size(target))
        awaitBalanced()
    }

    /** Duraklat → hemen Devam et: aynı kumandanın HEAD'i kesilen PUT'un bitmesini bekler. */
    @Test
    fun `same client head waits for interrupted put`() {
        val target = root.resolve("sur.bin")
        val (t, release) = slowPut(target, abort = true)
        Thread { Thread.sleep(150); release.countDown() }.start()
        head(target, overwrite = "0").use { r ->
            assertEquals(200, r.code)
            assertEquals("5", r.header("Upload-Offset"))
        }
        put(target, 10, ByteArray(5) { 7 }, contentRange = "bytes 5-9/10").use { assertEquals(201, it.code) }
        t.join(5000)
        assertEquals(10, Files.size(target))
        awaitBalanced()
    }

    /** Aynı kumandanın yeni PUT'u da eskisini bekler. */
    @Test
    fun `same client put waits for interrupted put`() {
        val target = root.resolve("sur2.bin")
        val (t, release) = slowPut(target, abort = true)
        Thread { Thread.sleep(150); release.countDown() }.start()
        put(target, 10, ByteArray(5) { 7 }, contentRange = "bytes 5-9/10").use { assertEquals(201, it.code) }
        t.join(5000)
        awaitBalanced()
    }

    @Test
    fun `fifth transfer → 429`() {
        val slow = (1..4).map { slowPut(root.resolve("s$it.bin")) }
        val f = root.resolve("a.bin").also { Files.write(it, data) }
        get(f).use { r ->
            assertEquals(429, r.code)
            assertEquals("unavailable", kotlinx.serialization.json.Json.parseToJsonElement(r.body!!.string()).jsonObject["code"]!!.jsonPrimitive.content)
        }
        // Sınır kumanda başınadır.
        get(f, token = "tok2").use { assertEquals(200, it.code) }
        slow.forEach { (t, release) -> release.countDown(); t.join(5000) }
        awaitBalanced()
        get(f).use { assertEquals(200, it.code) }
    }

    @Test
    fun `size mismatch leaves no target`() {
        val target = root.resolve("fazla.bin")
        put(target, 5, ByteArray(10)).use { r ->
            assertEquals(400, r.code)
        }
        assertFalse(Files.exists(target))
        assertTrue(Files.list(root).use { it.count() } == 0L, "yarım dosya kalmamalı")
        put(target, 10, ByteArray(4), contentRange = "bytes 0-3/9").use { assertEquals(400, it.code) }
        awaitBalanced()
    }

    @Test
    fun `cleanup removes indexed parts older than 24h`() {
        val target = root.resolve("eski.bin")
        put(target, 100, ByteArray(10)).use { assertEquals(204, it.code) }
        val part = Files.list(root).use { s -> s.filter { it.fileName.toString().endsWith(".rcpart") }.findFirst().get() }
        val target2 = root.resolve("yeni.bin")
        put(target2, 100, ByteArray(10)).use { assertEquals(204, it.code) }
        Files.setLastModifiedTime(part, FileTime.from(now.minus(Duration.ofHours(25))))
        handler.cleanup()
        assertFalse(Files.exists(part))
        head(target).use { assertEquals("0", it.header("Upload-Offset")) }
        head(target2).use { assertEquals("10", it.header("Upload-Offset")) }
        // Dizine kayıtlı olmayan .rcpart'a dokunulmaz.
        val foreign = root.resolve(".baska.bin.rcpart").also { Files.write(it, ByteArray(1)) }
        Files.setLastModifiedTime(foreign, FileTime.from(now.minus(Duration.ofDays(3))))
        handler.cleanup()
        assertTrue(Files.exists(foreign))
    }

    @Test
    fun `activity begin and close pairs balance including cancelled download`() {
        val big = ByteArray(20_000_000) { 1 }
        val f = root.resolve("buyuk.bin").also { Files.write(it, big) }
        get(f).use { r ->
            val src = r.body!!.source()
            src.require(1000)
            // Okumayı yarıda bırak: bağlantı kapanır, sunucu yazarken hata alır.
        }
        client.connectionPool.evictAll()
        awaitBalanced()
        get(root.resolve("yok")).close()
        put(root.resolve("k.bin"), 3, byteArrayOf(1, 2, 3)).close()
        head(root.resolve("k2.bin")).close()
        awaitBalanced()
        assertTrue(begun.get() >= 3)
    }
}
