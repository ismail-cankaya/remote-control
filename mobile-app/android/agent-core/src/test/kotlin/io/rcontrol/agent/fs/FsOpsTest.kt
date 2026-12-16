package io.rcontrol.agent.fs

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.MAX_MESSAGE_BYTES
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path
import java.time.Instant

class FsOpsTest {
    @TempDir
    lateinit var tmp: Path

    private lateinit var root: Path
    private lateinit var forbidden: Path
    private val changed = mutableListOf<Path>()
    private lateinit var fs: FsOps

    @BeforeEach
    fun setUp() {
        root = tmp.toRealPath().resolve("root").also(Files::createDirectories)
        forbidden = root.resolve("Android/data/io.rcontrol.mobile").also(Files::createDirectories)
        Files.writeString(forbidden.resolve("secret.txt"), "gizli")
        fs = FsOps(listOf(forbidden), { listOf(Root(root.toString(), "Dahili depolama", "drive", 100, 50)) }, onChanged = { changed += it })
    }

    private fun code(f: () -> Unit) = assertThrows(RpcException::class.java) { f() }.code

    private fun s(p: Path) = p.toString()

    @Test
    fun `rejects relative, dotdot, empty component, NUL`() {
        val sep = java.io.File.separator
        for (p in listOf("", "rel/x", s(root) + sep + ".." + sep + "x", s(root) + sep + sep + "x", s(root) + "\u0000x", s(root) + sep + "." + sep + "x")) {
            assertEquals(ErrorCodes.INVALID_PARAMS, code { fs.list(p, false) }, p)
        }
        // Sondaki ayırıcı kabul edilir.
        fs.list(s(root) + sep, false)
    }

    @Test
    fun `forbidden root and child`() {
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.list(s(forbidden), true) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.stat(s(forbidden.resolve("secret.txt"))) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.mkdir(s(forbidden.resolve("yeni"))) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.deletePermanent(s(forbidden.resolve("secret.txt"))) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.rename(s(forbidden.resolve("secret.txt")), "x.txt") })
        assertTrue(Files.exists(forbidden.resolve("secret.txt")))
    }

    @Test
    fun `forbidden through symlink`() {
        val link = root.resolve("kisayol")
        Files.createSymbolicLink(link, forbidden)
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.list(s(link), true) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.stat(s(link.resolve("secret.txt"))) })
        // Bağın kendisi silinebilir; hedefe dokunulmaz.
        fs.deletePermanent(s(link))
        assertFalse(Files.exists(link, LinkOption.NOFOLLOW_LINKS))
        assertTrue(Files.exists(forbidden.resolve("secret.txt")))
    }

    @Test
    fun `alias path resolving into forbidden`() {
        // /sdcard → /storage/self/primary → /storage/emulated/0 benzeri iki bağ zinciri.
        val a2 = tmp.resolve("self-primary")
        Files.createSymbolicLink(a2, root)
        val a1 = tmp.resolve("sdcard")
        Files.createSymbolicLink(a1, a2)
        val viaAlias = a1.resolve("Android/data/io.rcontrol.mobile")
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.list(s(viaAlias), true) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.deletePermanent(s(viaAlias)) })
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.mkdir(s(viaAlias.resolve("x"))) })
        // Takma ad ile izinli yol çalışır ve gerçek yola çözülür.
        assertEquals(s(root.resolve("Android")), fs.list(s(a1.resolve("Android")), true).path)
    }

    @Test
    fun `deleting a parent never removes the forbidden folder`() {
        assertEquals(ErrorCodes.PERMISSION_DENIED, code { fs.deletePermanent(s(root.resolve("Android"))) })
        assertTrue(Files.exists(forbidden.resolve("secret.txt")))
    }

    @Test
    fun `list hides dotfiles unless showHidden`() {
        Files.writeString(root.resolve(".nomedia"), "")
        Files.writeString(root.resolve("a.txt"), "abc")
        assertEquals(setOf("Android", "a.txt"), fs.list(s(root), false).entries.map { it.name }.toSet())
        val all = fs.list(s(root), true).entries
        assertEquals(setOf("Android", "a.txt", ".nomedia"), all.map { it.name }.toSet())
        assertTrue(all.first { it.name == ".nomedia" }.hidden)
    }

    @Test
    fun `list types file dir link with linkTarget`() {
        Files.writeString(root.resolve("f.txt"), "12345")
        Files.createDirectory(root.resolve("d"))
        Files.createSymbolicLink(root.resolve("lf"), root.resolve("f.txt"))
        Files.createSymbolicLink(root.resolve("ld"), root.resolve("d"))
        Files.createSymbolicLink(root.resolve("broken"), root.resolve("yok"))
        val e = fs.list(s(root), false).entries.associateBy { it.name }
        assertEquals("file", e.getValue("f.txt").type)
        assertEquals(5, e.getValue("f.txt").size)
        assertEquals("dir", e.getValue("d").type)
        assertEquals(0, e.getValue("d").size)
        assertEquals("link" to "file", e.getValue("lf").type to e.getValue("lf").linkTarget)
        assertEquals("link" to "dir", e.getValue("ld").type to e.getValue("ld").linkTarget)
        assertEquals("link", e.getValue("broken").type)
        assertNull(e.getValue("broken").linkTarget)
        val json = e.getValue("f.txt").toJson()
        val modified = json["modified"]!!.jsonPrimitive.content
        assertEquals(Instant.parse(modified).epochSecond * 1000, Instant.parse(modified).toEpochMilli()) // saniyeye kesilmiş
        assertTrue(modified.endsWith("Z"))
    }

    @Test
    fun `truncates at maxEntries`() {
        val small = FsOps(emptyList(), { emptyList() }, maxEntries = 3)
        repeat(5) { Files.writeString(root.resolve("f$it"), "") }
        val l = small.list(s(root), false)
        assertEquals(3, l.entries.size)
        assertTrue(l.truncated)
    }

    @Test
    fun `fitListing under 1 MiB with long names`() {
        val e = Entry("x".repeat(200), "file", null, 1, Instant.EPOCH, false, false)
        val l = Listing("/storage/emulated/0", List(10_000) { e.copy(name = "$it" + e.name) }, false)
        val fit = fitListing(l)
        assertTrue(fit.truncated)
        assertTrue(fit.entries.size in 1 until 10_000)
        assertTrue(fit.toJson().toString().toByteArray().size <= MAX_MESSAGE_BYTES - 4096)
        val small = Listing("/x", listOf(e), false)
        assertEquals(small, fitListing(small))
    }

    @Test
    fun `mkdir existing → conflict`() {
        fs.mkdir(s(root.resolve("yeni")))
        assertTrue(Files.isDirectory(root.resolve("yeni")))
        assertEquals(ErrorCodes.CONFLICT, code { fs.mkdir(s(root.resolve("yeni"))) })
        assertEquals(ErrorCodes.NOT_FOUND, code { fs.mkdir(s(root.resolve("yok/alt"))) })
    }

    @Test
    fun `rename with slash → invalid_params`() {
        Files.writeString(root.resolve("a.txt"), "")
        for (n in listOf("x/y", "", ".", "..", "a\u0000b")) {
            assertEquals(ErrorCodes.INVALID_PARAMS, code { fs.rename(s(root.resolve("a.txt")), n) }, n)
        }
    }

    @Test
    fun `rename existing → conflict`() {
        Files.writeString(root.resolve("a.txt"), "")
        Files.writeString(root.resolve("b.txt"), "")
        assertEquals(ErrorCodes.CONFLICT, code { fs.rename(s(root.resolve("a.txt")), "b.txt") })
        assertEquals(ErrorCodes.NOT_FOUND, code { fs.rename(s(root.resolve("yok.txt")), "c.txt") })
        assertEquals(s(root.resolve("c.txt")), fs.rename(s(root.resolve("a.txt")), "c.txt"))
        assertTrue(Files.exists(root.resolve("c.txt")))
    }

    @Test
    fun `deletePermanent does not follow dir symlink`() {
        val outside = tmp.resolve("disari").also(Files::createDirectories)
        Files.writeString(outside.resolve("kalsin.txt"), "x")
        val dir = root.resolve("klasor").also(Files::createDirectories)
        Files.createSymbolicLink(dir.resolve("bag"), outside)
        fs.deletePermanent(s(dir))
        assertFalse(Files.exists(dir))
        assertTrue(Files.exists(outside.resolve("kalsin.txt")))
    }

    @Test
    fun `recursive delete`() {
        val d = root.resolve("a/b/c").also(Files::createDirectories)
        Files.writeString(d.resolve("f.txt"), "x")
        fs.deletePermanent(s(root.resolve("a")))
        assertFalse(Files.exists(root.resolve("a")))
        assertEquals(ErrorCodes.NOT_FOUND, code { fs.deletePermanent(s(root.resolve("a"))) })
    }

    private fun router(allFiles: Boolean = true) = FsRouter(fs, { allFiles })

    private fun call(r: FsRouter, method: String, params: String): JsonElement = runBlocking {
        r.handle(ConnectionContext({}, {}).apply { markPaired("c") }, Request(1, method, Json.parseToJsonElement(params).jsonObject))
    }

    @Test
    fun `delete permanent false → unavailable no_recycle`() {
        Files.writeString(root.resolve("a.txt"), "")
        val p = Json.encodeToString(s(root.resolve("a.txt")))
        val e = assertThrows(RpcException::class.java) { call(router(), "fs.delete", """{"paths":[$p],"permanent":false}""") }
        assertEquals(ErrorCodes.UNAVAILABLE, e.code)
        assertEquals("no_recycle", e.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        assertTrue(Files.exists(root.resolve("a.txt")))
        // Kalıcı silme yol başına sonuç döner.
        val q = Json.encodeToString(s(root.resolve("yok")))
        val r = call(router(), "fs.delete", """{"paths":[$p,$q],"permanent":true}""").jsonObject["results"]!!.jsonArray
        assertTrue(r[0].jsonObject["ok"]!!.jsonPrimitive.boolean)
        assertFalse(r[1].jsonObject["ok"]!!.jsonPrimitive.boolean)
        assertEquals("not_found", r[1].jsonObject["code"]!!.jsonPrimitive.content)
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows(RpcException::class.java) { call(router(), "fs.delete", """{"paths":[],"permanent":true}""") }.code)
    }

    @Test
    fun `without all files access every fs method is permission_denied`() {
        for (m in listOf("fs.roots", "fs.list", "fs.stat", "fs.mkdir", "fs.rename", "fs.delete")) {
            val e = assertThrows(RpcException::class.java) { call(router(allFiles = false), m, "{}") }
            assertEquals(ErrorCodes.PERMISSION_DENIED, e.code, m)
            assertEquals("all_files", e.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        }
    }

    @Test
    fun `roots and list via router`() {
        val r = call(router(), "fs.roots", "{}").jsonObject
        assertEquals(java.io.File.separator, r["separator"]!!.jsonPrimitive.content)
        assertEquals("drive", r["roots"]!!.jsonArray[0].jsonObject["kind"]!!.jsonPrimitive.content)
        val l = call(router(), "fs.list", """{"path":${Json.encodeToString(s(root))}}""").jsonObject
        assertEquals(s(root), l["path"]!!.jsonPrimitive.content)
        assertFalse(l["truncated"]!!.jsonPrimitive.boolean)
        val st = call(router(), "fs.stat", """{"path":${Json.encodeToString(s(root.resolve("Android")))}}""").jsonObject
        assertEquals("dir", st["type"]!!.jsonPrimitive.content)
        assertEquals(s(root.resolve("Android")), st["path"]!!.jsonPrimitive.content)
    }

    @Test
    fun `onChanged called after mkdir rename delete`() {
        fs.mkdir(s(root.resolve("k")))
        fs.rename(s(root.resolve("k")), "m")
        fs.deletePermanent(s(root.resolve("m")))
        assertEquals(listOf(root.resolve("k"), root.resolve("k"), root.resolve("m"), root.resolve("m")), changed)
    }
}
