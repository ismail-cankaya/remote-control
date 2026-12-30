package io.rcontrol.agent.netguard

import io.rcontrol.agent.AgentCore
import io.rcontrol.agent.alerts.AlertClient
import io.rcontrol.agent.alerts.AlertRefused
import io.rcontrol.agent.alerts.AlertSubscription
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.pairing.PairedClient
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.TestWs
import io.rcontrol.agent.server.pinnedClient
import io.rcontrol.agent.testagent.FakePlatform
import io.rcontrol.agent.transfer.RefCountedActivity
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import org.junit.jupiter.api.io.TempDir
import java.io.File
import java.io.IOException
import java.nio.file.Path
import java.security.KeyPairGenerator
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.time.Instant
import java.util.Base64
import java.util.HexFormat
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.time.Duration.Companion.milliseconds

private fun obj(s: String) = Json.parseToJsonElement(s).jsonObject

/** Sahte motor: [reply] sonucu ya da `{"error":…}` verir. */
private class FakeEngine(var up: Boolean = true, var min: Int = 1, var max: Int = 1) : GuardEngine {
    @Volatile
    var present = true

    @Volatile
    var managers = listOf("tel-1")
    val seen = CopyOnWriteArrayList<JsonObject>()
    private var event: (String) -> Unit = {}
    private var gone = CompletableDeferred<Unit>()
    var reply: (JsonObject) -> String = { """{"result":{}}""" }

    override fun installed() = present
    override suspend fun connect(onEvent: (String) -> Unit): GuardConnection {
        if (!up || !present) throw IOException("yok")
        event = onEvent
        val lost = CompletableDeferred<Unit>().also { gone = it }
        return object : GuardConnection {
            override suspend fun lost() = lost.await()
            override fun close() {}
            override suspend fun call(line: String): String {
                if (lost.isCompleted) throw IOException("koptu")
                val m = obj(line).also { seen += it }
                val r = when (m["method"]!!.jsonPrimitive.content) {
                    "netguard.hello" -> """{"result":{"contract":$max,"minContract":$min,"engine":"0.7.0","features":["sites"]}}"""
                    "netguard.devices" -> """{"result":{"managers":[${managers.joinToString { "\"$it\"" }}]}}"""
                    "netguard.status" -> """{"result":{"engine":"0.7.0","hasManager":true}}"""
                    else -> reply(m)
                }
                return JsonObject(obj(r) + mapOf("v" to JsonPrimitive(1), "id" to m["id"]!!)).toString()
            }
        }
    }

    fun drop() {
        up = false
        gone.complete(Unit)
    }

    fun emit(s: String) = event(s)
    fun last(method: String) = seen.last { it["method"]!!.jsonPrimitive.content == method }
}

private suspend fun until(what: String, f: () -> Boolean) = withTimeout(5000) { while (!f()) delay(5) }.also { assertTrue(f(), what) }

class GuardTest {
    @TempDir
    lateinit var tmp: Path

    private val scope = CoroutineScope(Dispatchers.Default)
    private val changes = CopyOnWriteArrayList<Set<String>>()
    private val alerts = CopyOnWriteArrayList<Pair<Set<String>, String>>()

    private fun bridge(e: GuardEngine, removed: () -> Unit = {}) = GuardBridge(
        e, tmp.resolve("m.json").toFile(), { listOf("tel-1" to "Telefon") }, { changes += it },
        { to, what -> alerts += to to what }, removed, redial = 10.milliseconds, lostAfter = 60.milliseconds,
    )

    /** Sözleşmedeki her örnek köprüden geçer: istek aynı yazılır, yanıt ve hata aynı okunur. */
    @Test
    fun contract() = runBlocking {
        val f = File(System.getProperty("rc.vectors")).resolve("../netguard/messages.json")
        val steps = obj(f.readText())["steps"]!!.jsonArray.map { it.jsonObject }
        assertTrue(steps.size > 20)
        val e = FakeEngine()
        lateinit var step: JsonObject
        e.reply = { JsonObject(step.filterKeys { k -> k == "result" || k == "error" }).toString() }
        val b = bridge(e).also { it.start(scope) }
        until("bağlandı") { b.info.state == GUARD_READY }
        for (s in steps) {
            step = s
            val r = s["request"]!!.jsonObject
            val method = r["method"]!!.jsonPrimitive.content
            if (method in setOf("netguard.hello", "netguard.devices", "netguard.status")) continue
            val from = r["from"] as? JsonObject ?: JsonObject(emptyMap())
            fun flag(k: String) = from[k]?.jsonPrimitive?.boolean ?: false
            fun text(k: String) = from[k]?.jsonPrimitive?.content.orEmpty()
            val name = s["name"].toString()
            val got = runCatching {
                b.call(method, GuardFrom(text("id"), text("name"), flag("local"), flag("proof"), flag("bridge")), r["params"] as? JsonObject)
            }
            val want = s["error"] as? JsonObject
            if (want == null) {
                assertEquals(s["result"], got.getOrThrow(), name)
            } else {
                val x = got.exceptionOrNull() as GuardRefused
                assertEquals(want["code"]!!.jsonPrimitive.content, x.code, name)
                assertEquals(want["data"], x.data, name)
            }
            assertEquals(r - "v" - "id" - "from", e.last(method) - "v" - "id" - "from", name)
            assertEquals(from, e.last(method)["from"] ?: JsonObject(emptyMap()), name)
        }
        scope.cancel()
    }

    @Test
    fun `durunca, kaldırılınca ve sürüm uymayınca`() = runBlocking {
        val e = FakeEngine()
        var removed = 0
        val b = bridge(e) { removed++ }.also { it.start(scope) }
        until("yönetici") { b.isManager("tel-1") }
        e.emit("""{"v":1,"event":"netguard.alert","data":{"what":"vpn"}}""")
        assertEquals(listOf(setOf("tel-1") to "vpn"), alerts.toList())
        e.managers = listOf("tel-2") // görev devredildi: eskisi de öğrenir
        e.emit("""{"v":1,"event":"netguard.changed","data":{}}""")
        until("yeni yönetici") { b.isManager("tel-2") }
        until("eskisi de öğrendi") { setOf("tel-1", "tel-2") in changes }

        e.drop()
        until("durdu") { b.info.state == GUARD_STOPPED }
        assertThrows<GuardUnavailable> { runBlocking { b.call("netguard.rules.get", GuardFrom("tel-2"), null) } }
        until("durdu uyarısı") { alerts.size == 2 }
        delay(100)
        assertEquals(setOf("tel-2") to "stopped", alerts.last())
        assertEquals(2, alerts.size) // bir kez
        assertTrue(bridge(e).isManager("tel-2")) // yeniden başlayınca da bilinir

        e.max = 0
        e.up = true
        until("eski motor") { b.info == GuardInfo(GUARD_UPDATE, "engine", "0.7.0") }
        assertTrue(assertThrows<GuardUnavailable> { runBlocking { b.call("netguard.rules.get", GuardFrom(), null) } }.update)
        e.present = false
        e.drop()
        until("kaldırıldı") { removed == 1 }
        assertEquals(setOf("tel-2") to "removed", alerts.last())
        assertEquals(GUARD_ABSENT, b.info.state)
        assertTrue(b.known().isEmpty())
        scope.cancel()
    }

    @Test
    fun `beş yanlış beş dakika bekletir`() {
        var now = Instant.parse("2026-01-05T09:00:00Z")
        val dir = tmp.toFile()
        fun open() = GuardVault(dir, { now }, iterations = 1000)
        val v = open()
        v.setPassword("gizli")
        v.setKey("a", byteArrayOf(1))
        repeat(5) { assertEquals(PasswordResult.Wrong(4 - it), v.check("a", "yanlis")) }
        assertEquals(PasswordResult.Locked(300), v.check("a", "gizli"))
        assertEquals(PasswordResult.Ok, v.check("b", "gizli")) // sayaç kumandaya özgü
        now = now.plusSeconds(200)
        assertEquals(PasswordResult.Locked(100), open().check("a", "gizli")) // yeniden başlatmak sıfırlamaz
        now = now.minusSeconds(100_000) // saat geri alındı
        assertEquals(PasswordResult.Locked(300), open().check("a", "gizli"))
        now = now.plusSeconds(200_000)
        assertEquals(PasswordResult.Ok, open().check("a", "gizli"))
        assertFalse("gizli" in dir.resolve("netguard.json").readText())
        v.setPassword("yeni parola")
        assertEquals(null, v.key("a"))
        repeat(4000) { v.record(v.entry("a", "A", "x$it", "allowed", "y".repeat(100))) }
        assertEquals("x3999", v.audit().first().action)
        assertTrue(dir.resolve("netguard-audit.jsonl").length() < 600_000)
    }

    @Test
    fun `ajanda uçtan uca`() = runBlocking {
        val e = FakeEngine()
        val key = FileKeyMaterial.loadOrCreate(tmp.resolve("k"), "Test")
        val core = AgentCore(
            dataDir = tmp.resolve("RemoteControl"), key = key,
            platform = FakePlatform(Identity("d", "Test", appVersion = "0"), allFiles = true),
            roots = { emptyList() }, activity = RefCountedActivity({}, {}), host = "127.0.0.1", port = 0,
            hostIp = { "127.0.0.1" }, guardEngine = e,
        )
        val http = pinnedClient(key.fingerprint)
        try {
            for (id in listOf("tel-1", "tel-2")) core.store.add(PairedClient(id, "T $id", "android", Instant.now(), Instant.now()), "tok-$id")
            val port = core.start()
            fun open(id: String) = TestWs(http, "wss://127.0.0.1:$port/ws").also { it.hello(token = "tok-$id") }
            fun ask(ws: TestWs, m: String, p: String = "{}"): JsonObject {
                val id = ws.call(m, p)
                while (true) ws.nextObject().let { if (it["id"]?.jsonPrimitive?.content == "$id") return it }
            }
            fun reason(o: JsonObject) = o["error"]!!.jsonObject["data"]?.jsonObject?.get("reason")?.jsonPrimitive?.content
            val ws = open("tel-1")
            until("yetenek") { "\"netguard\":\"available\"" in ask(ws, "device.capabilities").toString() }
            until("hazır") { "\"state\":\"ready\"" in ask(ws, "netguard.status").toString() }

            // Telefonun başında parola konur; uzaktan konamaz.
            assertEquals("unknown_method", ask(ws, "netguard.password", """{"password":"gizli"}""")["error"]!!.jsonObject["code"]!!.jsonPrimitive.content)
            assertEquals("no_password", reason(ask(ws, "netguard.unlock", """{"password":"gizli"}""")))
            assertThrows<RpcException> { runBlocking { core.guard.local("netguard.rules.get", null) } }
            assertThrows<RpcException> { runBlocking { core.guard.local("netguard.password", obj("""{"password":"abc"}""")) } }
            assertTrue("\"unlocked\":true" in core.guard.local("netguard.password", obj("""{"password":"gizli"}""")).toString())
            core.guard.local("netguard.managers.set", obj("""{"id":"tel-1","name":"sahte ad"}"""))
            assertEquals(obj("""{"id":"tel-1","name":"T tel-1"}"""), e.last("netguard.managers.set")["params"])
            core.guard.local("netguard.lock", null)
            val again = assertThrows<RpcException> { runBlocking { core.guard.local("netguard.password", obj("""{"password":"baska"}""")) } }
            assertTrue("proof_required" in again.data.toString())

            assertEquals("proof_required", reason(ask(ws, "netguard.rules.get")))
            assertEquals("bad_password", reason(ask(ws, "netguard.unlock", """{"password":"yanlis"}""")))
            assertTrue("\"unlocked\":true" in ask(ws, "netguard.unlock", """{"password":"gizli"}""").toString())
            ask(ws, "netguard.rules.put", """{"list":{"seq":4,"mode":"list","sites":[{"site":"ornek.com","action":"block"}]}}""")
            assertEquals(obj("""{"id":"tel-1","name":"T tel-1","proof":true}"""), e.last("netguard.rules.put")["from"])
            val audit = ask(ws, "netguard.audit").toString()
            assertTrue("4. liste, yasaklılar kapalı, 1 site" in audit && "ornek" !in audit, audit)

            // Parmak izi: anahtar kaydedilir, sayı bir kez geçer.
            val pair = KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec("secp256r1")) }.generateKeyPair()
            fun b64(b: ByteArray) = Base64.getEncoder().encodeToString(b)
            ask(ws, "netguard.key", """{"key":"${b64(pair.public.encoded)}"}""")
            val other = KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec("secp384r1")) }.generateKeyPair()
            assertTrue("invalid_params" in ask(ws, "netguard.key", """{"key":"${b64(other.public.encoded)}"}""").toString())
            ask(ws, "netguard.lock")
            val nonce = ask(ws, "netguard.nonce")["result"]!!.jsonObject["nonce"]!!.jsonPrimitive.content
            val sig = Signature.getInstance("SHA256withECDSA").run {
                initSign(pair.private)
                update("rc-netguard-unlock\nd\n$nonce".toByteArray())
                b64(sign())
            }
            assertTrue("\"unlocked\":true" in ask(ws, "netguard.unlock", """{"signature":"$sig"}""").toString())
            assertEquals("bad_signature", reason(ask(ws, "netguard.unlock", """{"signature":"$sig"}""")))

            // Yönetici olmayan parolayı bilse de değiştiremez; motora gitmez.
            val stranger = open("tel-2")
            ask(stranger, "netguard.unlock", """{"password":"gizli"}""")
            val before = e.seen.count { "rules.put" in it["method"].toString() }
            assertEquals("not_manager", reason(ask(stranger, "netguard.rules.put", """{"list":{"seq":5}}""")))
            assertEquals("not_manager", reason(ask(stranger, "netguard.audit")))
            assertEquals(before, e.seen.count { "rules.put" in it["method"].toString() })
            e.reply = { """{"error":{"code":"stale","message":"eski","data":{"seq":9}}}""" }
            val stale = ask(ws, "netguard.rules.put", """{"list":{"seq":4}}""")
            assertTrue("\"seq\":9" in stale.toString() && "\"conflict\"" in stale.toString())

            // Uyarı yalnız yöneticiye; süren yoklamayı uyandırır.
            fun poll(id: String, wait: Int, token: String = "tok-$id") = AlertClient(
                AlertSubscription("d", "T", listOf("127.0.0.1" to port), HexFormat.of().formatHex(key.fingerprint), token, setOf("guard")),
                "127.0.0.1" to port,
            ).poll(wait)
            val waiting = java.util.concurrent.CompletableFuture.supplyAsync { poll("tel-1", 20) }
            delay(200)
            e.emit("""{"v":1,"event":"netguard.alert","data":{"what":"vpn"}}""")
            val got = waiting.get(5, java.util.concurrent.TimeUnit.SECONDS)
            assertEquals(listOf("guard" to "vpn"), got.alerts.map { it.kind to it.what })
            assertTrue(poll("tel-2", 0).alerts.isEmpty())
            assertEquals(401, assertThrows<AlertRefused> { poll("tel-1", 0, "yanlis") }.status)

            // Eşleşmesi kalkanın anahtarı da gider.
            core.store.revoke("tel-1")
            until("anahtar") { "tel-1" !in tmp.resolve("RemoteControl/netguard.json").toFile().readText() }
        } finally {
            core.stop()
        }
    }

    @Test
    fun `köprüsüz ajan`() = runBlocking {
        val r = GuardRouter(null, GuardVault(tmp.toFile()), io.rcontrol.agent.pairing.JsonFilePairedStore(tmp.resolve("p.json")), { "d" }, { _, _ -> error("") })
        assertEquals("""{"state":"absent"}""", r.local("netguard.status", null).toString())
        assertThrows<RpcException> { runBlocking { r.local("netguard.managers.get", null) } }
        Unit
    }
}
