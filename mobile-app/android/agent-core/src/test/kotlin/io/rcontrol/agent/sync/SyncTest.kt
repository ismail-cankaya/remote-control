package io.rcontrol.agent.sync

import com.sun.net.httpserver.HttpExchange
import com.sun.net.httpserver.HttpsConfigurator
import com.sun.net.httpserver.HttpsServer
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.agent.identity.FileKeyMaterial
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.junit.jupiter.api.io.TempDir
import java.io.File
import java.net.InetSocketAddress
import java.net.URLDecoder
import java.nio.file.Files
import java.security.MessageDigest
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.TreeMap
import java.util.concurrent.Executors
import javax.net.ssl.SSLContext

/** Bilgisayarın eşitleme uçlarını bellekte taklit eder (davranış: windows-agent `transfer/sync_test.go`). */
class SyncTest {
    @TempDir
    lateinit var dir: File

    private class Remote(val data: ByteArray, val modified: Long)

    private val files = TreeMap<String, Remote>(String.CASE_INSENSITIVE_ORDER)
    private val trash = mutableListOf<Pair<String, String>>()
    private val calls = mutableListOf<String>()
    private var gone = false
    private var hook: ((HttpExchange, Map<String, String>) -> Boolean)? = null
    private lateinit var server: HttpsServer
    private lateinit var target: BackupTarget
    private lateinit var phone: File
    private val time = 1_790_000_000_000L

    @BeforeEach
    fun start() {
        val key = FileKeyMaterial.loadOrCreate(dir.toPath().resolve("key").also { Files.createDirectories(it) }, "pc")
        server = HttpsServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.httpsConfigurator = HttpsConfigurator(SSLContext.getInstance("TLS").apply { init(key.keyManagers, null, null) })
        server.executor = Executors.newCachedThreadPool()
        server.createContext("/files") { x -> x.use { synchronized(files) { handle(it) } } }
        server.start()
        target = BackupTarget(
            "pc", listOf("127.0.0.1" to server.address.port), key.fingerprint.joinToString("") { "%02x".format(it) }, "tok", "D:\\Ev",
        )
        phone = File(dir, "telefon").apply { mkdirs() }
    }

    @AfterEach
    fun stop() = server.stop(0)

    private fun reply(x: HttpExchange, status: Int, body: String? = null) {
        val b = body?.encodeToByteArray()
        x.sendResponseHeaders(status, b?.size?.toLong() ?: -1)
        if (b != null) x.responseBody.write(b)
    }

    private fun handle(x: HttpExchange) {
        val q = x.requestURI.rawQuery.split('&').associate { it.substringBefore('=') to URLDecoder.decode(it.substringAfter('='), "UTF-8") }
        val what = "${x.requestMethod} ${x.requestURI.path}"
        calls += what
        if (hook?.invoke(x, q) == true) return
        assertEquals("D:\\Ev", q["root"])
        if (gone) return reply(x, 404, "{}")
        val rel = q["rel"] ?: ""
        val old = files[rel]
        when (what) {
            "GET /files/sync" -> reply(
                x, 200,
                files.entries.joinToString(",", "{\"files\":[", "]}") { (k, v) -> "{\"path\":\"$k\",\"size\":${v.data.size},\"modified\":${v.modified}}" },
            )
            "GET /files/sync/hash" ->
                reply(x, 200, "{\"sha256\":\"${MessageDigest.getInstance("SHA-256").digest(old!!.data).joinToString("") { "%02x".format(it) }}\"}")
            "DELETE /files/sync" -> when {
                old == null -> reply(x, 404, "{}")
                q["size"] != "${old.data.size}" || q["modified"] != "${old.modified}" -> reply(x, 409, "{}")
                else -> {
                    trash += rel to files.remove(rel)!!.data.decodeToString()
                    reply(x, 204)
                }
            }
            "HEAD /files/upload" -> {
                x.responseHeaders.add("Upload-Offset", "0")
                reply(x, 200)
            }
            "PUT /files/upload" -> {
                val data = x.requestBody.readBytes()
                if (old != null) {
                    if (q["oldSize"] != "${old.data.size}" || q["oldModified"] != "${old.modified}") return reply(x, 409, "{}")
                    trash += rel to old.data.decodeToString()
                }
                val at = q.getValue("modified").toLong() / 2000 * 2000 // FAT32 gibi yuvarlar
                files[rel] = Remote(data, at)
                x.responseHeaders.add("Existing-Size", "${data.size}")
                x.responseHeaders.add("Existing-Modified", "$at")
                reply(x, 201)
            }
            "GET /files/download" -> {
                val f = files[q.getValue("path").removePrefix("D:\\Ev\\").replace('\\', '/')] ?: return reply(x, 404, "{}")
                x.responseHeaders.add("ETag", "\"%x-%x\"".format(f.data.size, f.modified * 1_000_000 + 700))
                val from = x.requestHeaders.getFirst("Range")?.removePrefix("bytes=")?.removeSuffix("-")?.toInt() ?: 0
                val part = f.data.copyOfRange(from, f.data.size)
                x.sendResponseHeaders(if (from > 0) 206 else 200, if (part.isEmpty()) -1 else part.size.toLong())
                x.responseBody.write(part)
            }
            else -> error(what)
        }
    }

    private fun pc(path: String, text: String, at: Long = time) {
        files[path] = Remote(text.encodeToByteArray(), at)
    }

    private fun tel(path: String, text: String, at: Long = time) {
        File(phone, path).apply { parentFile.mkdirs() }.apply { writeText(text) }.setLastModified(at)
    }

    private val folder get() = LocalFolder(phone) { LocalDate.of(2026, 12, 25) }
    private val stateFile get() = File(dir, "state/1.json")

    private fun run(mass: Boolean = false, retries: List<Long> = listOf(5, 5)): SyncProgress {
        calls.clear()
        return SyncRun(target, folder, SyncState(stateFile), mass, {}, {}, retries, now = { LocalDateTime.of(2026, 12, 25, 14, 30) }).run()
    }

    private fun phoneFiles() = folder.list().associate { it.path to File(phone, it.path).readText() }.toSortedMap()
    private fun pcFiles() = files.mapValues { it.value.data.decodeToString() }.toSortedMap()
    private fun phoneTrash(path: String) = File(phone, "$SYNC_TRASH/2026-12-25/$path").readText()

    @Test
    fun `ilk eslitleme birlestirir, sonraki bosa calisir`() {
        tel("a.txt", "a")
        tel("ortak.txt", "aynı")
        tel("eskitarih.txt", "aynı içerik", time - 99_000)
        pc("ortak.txt", "aynı")
        pc("eskitarih.txt", "aynı içerik")
        pc("klasör/alt/b.txt", "b")
        val r = run()
        assertEquals(SyncProgress(3, 3, sent = 1, received = 1, name = "", finished = true), r)
        assertEquals(phoneFiles(), pcFiles())
        assertEquals(4, files.size)
        assertEquals(time, File(phone, "klasör/alt/b.txt").lastModified())
        assertEquals(0, run().total)
        assertEquals(listOf("GET /files/sync"), calls)
        assertEquals(emptyList<Any>(), trash)
    }

    @Test
    fun `degisiklik ve silme iki yone de gider, eskiler cope tasinir`() {
        for (n in listOf("1", "2", "3", "4", "5", "k/6")) tel("$n.txt", "eski $n")
        run()
        tel("1.txt", "telefonda yeni", time + 60_000)
        pc("2.txt", "pc'de yeni", time + 60_000)
        File(phone, "3.txt").delete()
        files.remove("k/6.txt")
        val r = run()
        assertEquals(1, r.sent)
        assertEquals(1, r.received)
        assertEquals(2, r.trashed)
        assertNull(r.error)
        assertEquals(phoneFiles(), pcFiles())
        assertEquals("telefonda yeni", pcFiles()["1.txt"])
        assertEquals("pc'de yeni", phoneFiles()["2.txt"])
        assertEquals(listOf("3.txt" to "eski 3", "1.txt" to "eski 1"), trash)
        assertEquals("eski 2", phoneTrash("2.txt"))
        assertEquals("eski k/6", phoneTrash("k/6.txt"))
        assertFalse(File(phone, "k").exists())
        assertEquals(0, run().total)
    }

    @Test
    fun `cakismada ikisi de kalir, degisiklik silmeyi yener`() {
        for (n in listOf("a", "b", "c")) tel("$n.txt", "eski")
        run()
        tel("a.txt", "telefon", time + 60_000)
        pc("a.txt", "bilgisayar", time + 70_000)
        File(phone, "b.txt").delete()
        pc("b.txt", "silinmesin", time + 60_000)
        tel("c.txt", "bu da", time + 60_000)
        files.remove("c.txt")
        val r = run()
        assertEquals(1, r.conflicts)
        assertEquals(0, r.trashed)
        val want = sortedMapOf(
            "a.txt" to "bilgisayar", "a (telefondaki, 2026-12-25 14.30).txt" to "telefon", "b.txt" to "silinmesin", "c.txt" to "bu da",
        )
        assertEquals(want, phoneFiles())
        assertEquals(want, pcFiles())
        assertEquals(0, run().total)
    }

    @Test
    fun `toplu silme ve kayip klasor durdurur`() {
        for (n in 1..12) tel("$n.txt", "$n")
        run()
        files.clear()
        val r = run()
        assertEquals("mass_delete", r.error)
        assertEquals(12, r.ask)
        assertEquals(12, phoneFiles().size)
        gone = true
        assertEquals("folder", run().error)
        gone = false
        assertEquals(12, run(mass = true).trashed)
        assertEquals("7", phoneTrash("7.txt"))
        phone.renameTo(File(dir, "başka"))
        pc("x.txt", "x")
        assertEquals("local", run(mass = true).error)
        assertEquals(1, files.size)
    }

    @Test
    fun `kayit kaybolursa hicbir sey silinmez`() {
        tel("a.txt", "a")
        tel("b.txt", "b")
        run()
        files.remove("a.txt")
        stateFile.writeText("bozuk")
        val r = run()
        assertEquals(0, r.trashed)
        assertEquals(2, files.size)
    }

    @Test
    fun `arada degisen dosyaya dokunulmaz`() {
        tel("a.txt", "a")
        run()
        pc("a.txt", "yeni pc", time + 60_000)
        hook = { x, _ ->
            if (x.requestURI.path == "/files/download") tel("a.txt", "o sırada yazıldı", time + 90_000)
            false
        }
        val r = run()
        assertEquals(1, r.failed)
        assertEquals("o sırada yazıldı", phoneFiles()["a.txt"])
        hook = null
        assertEquals(1, run().conflicts) // ikisi de değişmişti
        assertEquals(phoneFiles(), pcFiles())
    }

    @Test
    fun `yarim inen surer, kopunca yeniden denenir`() {
        pc("b.bin", "0123456789")
        folder.part(SyncFile("b.bin", 10, time)).writeText("01234")
        var range: String? = null
        var fails = 1
        hook = { x, _ ->
            range = x.requestHeaders.getFirst("Range") ?: range
            if (fails-- > 0) { x.close(); true } else false
        }
        assertNull(run().error)
        assertEquals("bytes=5-", range)
        assertEquals("0123456789", phoneFiles()["b.bin"])
        hook = { x, _ -> x.close(); true }
        assertEquals("connection", run().error)
        hook = { x, _ -> x.sendResponseHeaders(401, -1); true }
        assertEquals("unpaired", run().error)
    }

    @Test
    fun `adlar`() {
        // Windows bu adla dosya açamaz; atlama yalnız Linux ve Android'de denenir.
        val colon = File.separatorChar == '/'
        if (colon) tel("a:b.txt", "x")
        tel("Foto.JPG", "1")
        tel("Thumbs.db", "x")
        pc("foto.jpg", "1")
        val r = run()
        assertEquals(if (colon) 1 else 0, r.skipped)
        assertEquals(setOf("foto.jpg"), files.keys.toSet())
        for (n in listOf("CON", "nul.txt", "a.", "a ", "a?b", "")) assertFalse(windowsNameOk(n), n)
        for (n in listOf("CONSOLE", "ş".repeat(200), ".gizli", "a.b.c")) assertTrue(windowsNameOk(n), n)
        assertEquals("k/.gizli (telefondaki, T 2)", conflictPath("k/.gizli", "T", 2))
        for (p in listOf("../x", "a//b", "", "$SYNC_TRASH/x", "a/../../x")) assertThrows<IllegalArgumentException>(p) { folder.file(p) }
        val out = File(dir, "disari").apply { mkdirs() }
        Files.createSymbolicLink(File(phone, "bag").toPath(), out.toPath())
        assertThrows<FolderUnreadable> { folder.file("bag/x.txt") }
        assertEquals(if (colon) 2 else 1, folder.list().count { it.path != "Thumbs.db" })
    }

    @Test
    fun `copun suresi`() {
        for (d in listOf("2026-11-01", "2026-12-01", "elle")) File(phone, "$SYNC_TRASH/$d/k").mkdirs()
        folder.purge()
        assertEquals(setOf("2026-12-01", "elle"), File(phone, SYNC_TRASH).list()!!.toSet())
    }

    @Test
    fun `ic ice klasor`() {
        val flip = object : io.rcontrol.agent.store.Sealer {
            override fun seal(plain: ByteArray) = plain
            override fun open(sealed: ByteArray) = sealed
        }
        val s = SyncStore(File(dir, "s.bin"), flip)
        s.put(SyncEntry("1", target, "/sd/Belge", lastError = "unpaired"))
        assertTrue(s.overlaps("pc", "/sd/belge/alt", "E:\\"))
        assertTrue(s.overlaps("pc", "/sd/Müzik", "D:\\ev\\alt"))
        assertFalse(s.overlaps("pc", "/sd/Belge2", "D:\\Ev2"))
        assertFalse(s.overlaps("pc2", "/sd/Belge", "D:\\Ev"))
        s.sync(listOf(target.copy(token = "yeni", folder = "")))
        assertEquals("yeni" to "D:\\Ev", s.get("1")!!.target.let { it.token to it.folder })
        assertNull(s.get("1")!!.lastError)
        s.sync(emptyList())
        assertEquals(0, s.list().size)
    }
}
