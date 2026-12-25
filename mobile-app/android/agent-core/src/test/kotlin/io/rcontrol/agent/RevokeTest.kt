package io.rcontrol.agent

import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.pairing.PairedClient
import io.rcontrol.agent.server.SilentWs
import io.rcontrol.agent.server.pinnedClient
import io.rcontrol.agent.testagent.FakePlatform
import io.rcontrol.agent.transfer.RefCountedActivity
import kotlinx.coroutines.runBlocking
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.MediaType
import okhttp3.Request
import okhttp3.RequestBody
import okio.BufferedSink
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.file.Files
import java.nio.file.Path
import java.time.Instant
import java.util.concurrent.CompletableFuture
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Eşleştirmesi kaldırılan, kapanışı yanıtlamayan kumanda hiçbir şeyi sürdüremez. */
class RevokeTest {
    @TempDir
    lateinit var tmp: Path
    private lateinit var root: Path
    private lateinit var key: FileKeyMaterial
    private lateinit var core: AgentCore
    private var port = 0

    @BeforeEach
    fun setUp() = runBlocking {
        root = Files.createDirectories(tmp.toRealPath().resolve("files"))
        key = FileKeyMaterial.loadOrCreate(tmp.resolve("k"), "Test")
        core = AgentCore(
            dataDir = tmp.resolve("RemoteControl"),
            key = key,
            platform = FakePlatform(Identity("d", "Test", appVersion = "0"), allFiles = true),
            roots = { listOf(Root(root.toString(), "kök", "drive", 0, 0)) },
            activity = RefCountedActivity({}, {}),
            host = "127.0.0.1",
            port = 0,
            hostIp = { "127.0.0.1" },
        )
        port = core.start()
        core.store.add(PairedClient("c1", "PC", "windows", Instant.now(), Instant.now()), "tok")
    }

    @AfterEach
    fun tearDown() = runBlocking { core.stop() }

    private fun until(what: String, ms: Long = 5000, ok: () -> Boolean) {
        val end = System.nanoTime() + ms * 1_000_000
        while (!ok()) {
            check(System.nanoTime() < end) { what }
            Thread.sleep(20)
        }
    }

    private fun SilentWs.mkdir(id: Int, name: String) =
        sendText("""{"id":$id,"method":"fs.mkdir","params":{"path":"${root.resolve(name).toString().replace("\\", "\\\\")}"}}""")

    private fun files(what: String, name: String) = Request.Builder()
        .url("https://127.0.0.1:$port/files/$what".toHttpUrl().newBuilder().addQueryParameter("path", root.resolve(name).toString()).build())
        .header("Authorization", "Bearer tok")

    @Test
    fun `requests after revoke do not run and the connection is cut`() {
        SilentWs(key.fingerprint, port).use { ws ->
            ws.hello("tok")
            ws.mkdir(2, "once")
            until("eşleşmiş istek çalışmadı") { Files.exists(root.resolve("once")) }
            assertEquals(1, core.pairedCount.value)
            assertTrue(core.store.revoke("c1"))
            assertEquals(0, core.pairedCount.value)
            var cut = false
            for (i in 0 until 50) {
                try {
                    ws.mkdir(10 + i, "sonra$i")
                } catch (_: IOException) {
                    cut = true
                    break
                }
                Thread.sleep(100)
            }
            assertTrue(cut, "bağlantı kesilmedi")
        }
        assertEquals(listOf("once"), Files.list(root).use { s -> s.map { it.fileName.toString() }.toList() })
    }

    @Test
    fun `silent connection is cut after revoke`() {
        SilentWs(key.fingerprint, port).use { ws ->
            ws.hello("tok")
            until("eşleşmedi") { core.pairedCount.value == 1 }
            core.store.revoke("c1")
            val ended = CompletableFuture.supplyAsync { ws.awaitEnd() }
            assertTrue(ended.get(6, TimeUnit.SECONDS))
        }
    }

    @Test
    fun `running download stops`() {
        val size = 64L shl 20
        RandomAccessFile(root.resolve("big.bin").toFile(), "rw").use { it.setLength(size) }
        val http = pinnedClient(key.fingerprint).newBuilder().readTimeout(10, TimeUnit.SECONDS).build()
        http.newCall(files("download", "big.bin").build()).execute().use { r ->
            val body = r.body!!.source()
            var got = body.readByteArray(1 shl 20).size.toLong()
            core.store.revoke("c1")
            val buf = ByteArray(1 shl 16)
            val cut = runCatching {
                while (true) {
                    val n = body.read(buf)
                    if (n < 0) break
                    got += n
                }
            }.exceptionOrNull()
            assertTrue(cut is IOException, "$cut")
            assertTrue(got < size, "$got")
        }
        http.newCall(files("download", "big.bin").build()).execute().use { assertEquals(401, it.code) }
    }

    @Test
    fun `running upload does not finish`() {
        val half = CountDownLatch(1)
        val revoked = CountDownLatch(1)
        val body = object : RequestBody() {
            override fun contentType(): MediaType? = null
            override fun contentLength() = 20L
            override fun writeTo(sink: BufferedSink) {
                sink.writeUtf8("0123456789").flush()
                half.countDown()
                revoked.await(5, TimeUnit.SECONDS)
                sink.writeUtf8("abcdefghij").flush()
            }
        }
        val http = pinnedClient(key.fingerprint).newBuilder().readTimeout(10, TimeUnit.SECONDS).build()
        val req = files("upload", "yeni.bin").let {
            val u = it.build().url.newBuilder().addQueryParameter("size", "20").build()
            it.url(u).put(body).build()
        }
        val code = CompletableFuture.supplyAsync {
            runCatching { http.newCall(req).execute().use { it.code } }.getOrDefault(0)
        }
        assertTrue(half.await(5, TimeUnit.SECONDS))
        until("yarım dosya yok") { Files.exists(root.resolve(".yeni.bin.rcpart")) }
        core.store.revoke("c1")
        revoked.countDown()
        val c = code.get(12, TimeUnit.SECONDS)
        assertFalse(c in 200..299, "$c")
        assertFalse(Files.exists(root.resolve("yeni.bin")))
    }
}
