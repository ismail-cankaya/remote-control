package io.rcontrol.agent.lock

import io.rcontrol.agent.AgentCore
import io.rcontrol.agent.alerts.AlertClient
import io.rcontrol.agent.alerts.AlertSubscription
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.netguard.GuardVault
import io.rcontrol.agent.pairing.PairedClient
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.TestWs
import io.rcontrol.agent.server.pinnedClient
import io.rcontrol.agent.testagent.FakePlatform
import io.rcontrol.agent.transfer.RefCountedActivity
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Path
import java.time.Instant
import java.util.HexFormat

private fun obj(s: String) = Json.parseToJsonElement(s).jsonObject
private fun RpcException.reason() = data?.jsonObject?.get("reason")?.jsonPrimitive?.content

class PhoneLockTest {
    @TempDir
    lateinit var tmp: Path

    private var ms = 1_000_000L
    private val sent = mutableListOf<Pair<List<String>, String>>()
    private val mum = LockManager("anne", "Annem")
    private val tablet = LockManager("tablet", "Tablet")

    private fun open() = tmp.toFile().let {
        PhoneLock(it, clock = { ms }, vault = GuardVault(it, iterations = 1000, name = "lock-code"))
    }

    private fun PhoneLock.here(m: String, p: String = "{}") = local(m, obj(p)) { to, w -> sent += to.map { it.id } to w }
    private fun PhoneLock.locked() = apply {
        ask(mum)
        here("lock.answer", """{"approve":true}""")
    }

    private fun refused(f: () -> Unit) = assertThrows<RpcException> { f() }.let { it.reason() ?: it.code }

    @Test
    fun `istek onaylanir, kilit kapali acilsa da kalir`() {
        val l = open()
        l.require()
        assertTrue(l.ask(mum))
        assertEquals("locked", refused { l.ask(tablet) })
        assertEquals("pending", l.here("lock.get")["state"]!!.jsonPrimitive.content)
        l.here("lock.answer", """{"approve":false}""")
        assertFalse(l.on)
        l.ask(mum)
        ms += 10 * 60_000
        assertEquals("invalid_params", refused { l.here("lock.answer", """{"approve":true}""") }) // süresi doldu
        l.locked()
        assertEquals(listOf(listOf("anne") to "on"), sent)
        assertEquals("locked", refused { l.require() })
        val again = open()
        assertTrue(again.closed)
        assertFalse(again.ask(mum)) // zaten yönetiyor
        assertEquals("locked", refused { again.ask(tablet) })
    }

    @Test
    fun `izin on dakika surer, yoneteni silmeye yetmez`() {
        val l = open().locked()
        l.here("lock.ask")
        l.here("lock.ask")
        assertEquals(listOf("on", "ask"), sent.map { it.second })
        assertEquals("locked", refused { l.permit("tablet", true) })
        l.permit("anne", false)
        assertEquals("too_soon", refused { l.here("lock.ask") })
        l.permit("anne", true)
        assertEquals("600", l.here("lock.get")["permitSeconds"]!!.jsonPrimitive.content)
        l.require()
        l.requireRevoke("tablet")
        assertEquals("locked", refused { l.requireRevoke("anne") })
        ms += 10 * 60_000
        assertEquals("locked", refused { l.require() })
    }

    @Test
    fun `kurtarma kodu ve yedek`() {
        val l = open().locked()
        assertEquals("invalid_params", refused { l.recover("1") })
        assertEquals("locked", refused { l.newCode("tablet") })
        val old = l.newCode("anne")
        val code = l.newCode("anne")
        assertTrue(code.matches(Regex("\\d{12}")) && code != old)
        assertEquals("bad_password", refused { l.recover(old) })
        assertEquals("invalid_params", refused { l.setManager("anne", mum, false) })
        l.setManager("anne", tablet, true)
        l.forget("anne") // yerine yedek geçer
        assertEquals(listOf(tablet), l.managers)
        l.forget("tablet")
        assertTrue(l.closed && l.view()["managerGone"] != null)
        assertTrue(l.ask(mum)) // yeniden onayla üstlenir
        l.here("lock.answer", """{"approve":true}""")
        l.here("lock.recover", """{"code":"${code.take(4)} ${code.substring(4, 8)}-${code.drop(8)}"}""")
        assertEquals(listOf("anne") to "open", sent.last())
        assertFalse(open().on)
        assertNull(open().view()["recovery"])
        assertEquals("invalid_params", refused { l.recover(code) })
    }

    @Test
    fun `secilen islevler izin surerken aciktir`() {
        val l = open()
        assertThrows<RpcException> { l.ask(mum, setOf("ucus")) }
        l.ask(mum, setOf("camera"))
        assertFalse(l.closed("camera"))
        l.here("lock.answer", """{"approve":true}""")
        assertTrue(l.closed("camera"))
        assertFalse(l.closed("files"))
        assertFalse(l.ask(mum, setOf("files", "camera"))) // onaysız değişir
        l.ask(mum) // 7.4.3 kumandası değiştirmez
        l.setManager("anne", tablet, true)
        assertTrue(open().closed("files"))
        assertEquals("""["camera","files"]""", l.view()["closed"].toString())
        l.ask(mum, setOf("app")) // uygulamanın tamamı
        assertTrue(l.closed("power") && l.closed("app"))
        assertEquals(l.view()["known"], l.view()["closed"])
        l.ask(mum, setOf("files", "camera"))
        l.permit("anne", true)
        assertFalse(l.closed("files"))
        assertEquals("[]", l.view()["closed"].toString())
        assertEquals("""["camera","files"]""", l.view()["functions"].toString())
    }

    @Test
    fun `yanlis kod bes kezden sonra bekletir`() {
        val l = open().locked()
        val code = l.newCode("anne")
        repeat(5) { assertEquals("bad_password", refused { l.recover("0") }) }
        assertEquals("locked_out", refused { l.recover(code) })
        assertEquals("locked_out", refused { open().recover(code) })
    }

    @Test
    fun `kumanda uzaktan kilitler ve uyari alir`() = runBlocking {
        val key = FileKeyMaterial.loadOrCreate(tmp.resolve("key"), "test")
        val core = AgentCore(
            dataDir = tmp.resolve("veri"), key = key, platform = FakePlatform(Identity("d", "Telefon", appVersion = "0"), allFiles = true),
            roots = { emptyList() }, activity = RefCountedActivity({}, {}), host = "127.0.0.1", port = 0, hostIp = { "127.0.0.1" },
        )
        val http = pinnedClient(key.fingerprint)
        try {
            for (id in listOf("anne", "tablet")) core.store.add(PairedClient(id, id, "android", Instant.now(), Instant.now()), "tok-$id")
            val port = core.start()
            fun open(id: String) = TestWs(http, "wss://127.0.0.1:$port/ws").also { it.hello(token = "tok-$id") }
            fun ask(ws: TestWs, m: String, p: String = "{}"): JsonObject {
                val id = ws.call(m, p)
                while (true) ws.nextObject().let { if (it["id"]?.jsonPrimitive?.content == "$id") return it }
            }
            fun result(o: JsonObject) = o["result"]!!.jsonObject
            fun local(m: String, p: String = "{}") = core.lock.local(m, obj(p), core::lockAlert)
            val anne = open("anne")
            val other = open("tablet")
            assertTrue("\"lock.settings\":\"available\"" in ask(anne, "device.capabilities").toString())
            assertEquals("pending", result(ask(anne, "lock.set", """{"accounts":[],"functions":["power"]}"""))["state"]!!.jsonPrimitive.content)
            core.admin.call("admin.pairing.start", null)
            local("lock.answer", """{"approve":true}""")
            while (true) if (anne.nextObject()["event"]?.jsonPrimitive?.content == "lock.changed") break
            assertTrue(core.lock.closed("power"))
            assertTrue("invalid_params" in ask(anne, "lock.set", """{"functions":"power"}""").toString())
            val v = result(ask(anne, "lock.code"))
            assertEquals(12, v["code"]!!.jsonPrimitive.content.length)
            assertEquals(listOf("tablet"), v["devices"]!!.jsonArray.map { it.jsonObject["id"]!!.jsonPrimitive.content })
            assertNull(result(ask(other, "lock.get"))["managers"])
            assertTrue("\"locked\"" in ask(other, "lock.remove").toString())
            local("lock.ask")
            val sub = AlertSubscription("d", "T", listOf("127.0.0.1" to port), HexFormat.of().formatHex(key.fingerprint), "tok-anne", setOf("lock"))
            val got = AlertClient(sub, "127.0.0.1" to port).poll(5).alerts
            assertEquals(listOf("on", "ask"), got.map { it.what })
            assertEquals("Telefon", got.last().account)
            assertEquals("off", result(ask(anne, "lock.remove"))["state"]!!.jsonPrimitive.content)
            // Eşleşmesi kaldırılan kumanda kilidi artık yönetmez.
            ask(anne, "lock.set")
            local("lock.answer", """{"approve":true}""")
            core.store.revoke("anne")
            assertTrue(core.lock.closed && core.lock.managers.isEmpty())
        } finally {
            core.stop()
        }
    }
}
