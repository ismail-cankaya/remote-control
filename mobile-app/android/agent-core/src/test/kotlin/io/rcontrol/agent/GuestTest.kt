package io.rcontrol.agent

import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.pairing.JsonFilePairedStore
import io.rcontrol.agent.pairing.PairedClient
import io.rcontrol.agent.server.TestWs
import io.rcontrol.agent.server.pinnedClient
import io.rcontrol.agent.testagent.FakePlatform
import io.rcontrol.agent.transfer.RefCountedActivity
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.Request
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Files
import java.nio.file.Path
import java.time.Instant

/** Misafir yalnız ekranı izler, süresi dolunca bağlantısı ve kaydı biter (ADR-0097). */
class GuestTest {
    @TempDir
    lateinit var tmp: Path
    private lateinit var key: FileKeyMaterial
    private lateinit var core: AgentCore
    private var port = 0

    @BeforeEach
    fun setUp() = runBlocking {
        val root = Files.createDirectories(tmp.toRealPath().resolve("files"))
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
    }

    @AfterEach
    fun tearDown() = runBlocking { core.stop() }

    private fun guest(seconds: Long) = core.store.add(
        PairedClient("konuk", "Konuk", "android", Instant.now(), Instant.now(), Instant.now().plusSeconds(seconds)), "tok",
    )

    private fun connect() = TestWs(pinnedClient(key.fingerprint), "wss://127.0.0.1:$port/ws")

    private fun TestWs.request(raw: String): JsonObject {
        send(raw)
        return nextObject()
    }

    private fun hello(ws: TestWs, token: String = "") = ws.request(
        """{"id":1,"method":"hello","params":{"protocolVersion":1,"token":"$token","deviceId":"k","deviceName":"K","platform":"android","appVersion":"0"}}""",
    )

    @Test
    fun onlyWatches() {
        guest(3600)
        val ws = connect()
        val h = hello(ws, "tok")["result"]!!.jsonObject
        assertEquals("true", h["paired"]!!.jsonPrimitive.content)
        assertNotNull(h["guestUntil"])
        for (m in listOf("fs.roots", "system.info", "power.lock", "screen.record", "clipboard.set", "notification.list", "netguard.info", "yeni.metot")) {
            val e = ws.request("""{"id":2,"method":"$m","params":{}}""")["error"]!!.jsonObject
            assertEquals("permission_denied", e["code"]!!.jsonPrimitive.content, m)
            assertEquals("guest", e["data"]!!.jsonObject["reason"]!!.jsonPrimitive.content, m)
        }
        val caps = ws.request("""{"id":3,"method":"device.capabilities","params":{}}""")["result"]!!.jsonObject
        assertEquals("true", caps["guest"]!!.jsonPrimitive.content)
        assertNull(caps["permissions"])
        assertTrue(caps["capabilities"]!!.jsonObject.all { (_, v) -> v.jsonPrimitive.content == "unsupported" }) // bu ajanda ekran yok
        pinnedClient(key.fingerprint).newCall(
            Request.Builder().url("https://127.0.0.1:$port/files/download?path=x").header("Authorization", "Bearer tok").build(),
        ).execute().use { assertEquals(401, it.code) }
        ws.closeClient()
    }

    @Test
    fun expiryClosesAndForgets() {
        guest(2)
        val ws = connect()
        hello(ws, "tok")
        ws.awaitClosed()
        assertTrue(core.store.all().isEmpty())
        val again = connect()
        assertEquals("true", hello(again, "tok")["result"]!!.jsonObject["tokenRejected"]!!.jsonPrimitive.content)
        again.closeClient()
    }

    @Test
    fun guestCodePairsForThatLong() {
        fun claim(): JsonObject {
            val uri = core.admin.call("admin.pairing.start", JsonObject(mapOf("guestMinutes" to JsonPrimitive(30)))).jsonObject["qrUri"]!!.jsonPrimitive.content
            val ws = connect()
            hello(ws)
            val secret = Regex("&s=([^&]+)").find(uri)!!.groupValues[1]
            return ws.request("""{"id":2,"method":"pairing.claim","params":{"secret":"$secret","clientId":"k","clientName":"K","platform":"android"}}""")
                .also { ws.closeClient() }
        }
        val until = Instant.parse(claim()["result"]!!.jsonObject["guestUntil"]!!.jsonPrimitive.content)
        assertTrue(until.isAfter(Instant.now().plusSeconds(29 * 60)) && until.isBefore(Instant.now().plusSeconds(30 * 60 + 1)))
        val listed = core.admin.call("admin.devices.list", null).jsonObject["devices"]!!.jsonArray.single().jsonObject
        assertEquals(until.toString(), listed["guestUntil"]!!.jsonPrimitive.content)
        assertTrue(core.store.list().isEmpty())
        // Tam eşleşmiş cihazın kimliğiyle gelen misafir onun yerine geçemez.
        core.store.add(PairedClient("k", "K", "android", Instant.now(), Instant.now()), "tam")
        assertEquals("already_paired", claim()["error"]!!.jsonObject["data"]!!.jsonObject["reason"]!!.jsonPrimitive.content)
        assertNotNull(core.store.findByToken("tam"))
    }

    @Test
    fun expiredGuestLeavesTheFile() {
        val p = tmp.resolve("p.json")
        var now = Instant.parse("2026-12-11T10:00:00Z")
        val s = JsonFilePairedStore(p) { now }
        s.add(PairedClient("k", "K", "android", now, now, now.plusSeconds(60)), "tok")
        assertNull(s.findByToken("tok"))
        assertNotNull(s.findSession("tok"))
        now = now.plusSeconds(60)
        assertNull(s.findSession("tok"))
        s.add(PairedClient("ev", "Ev", "android", now, now), "t2")
        now = now.minusSeconds(60) // saat geri alınsa da dönmez
        assertNull(JsonFilePairedStore(p) { now }.findSession("tok"))
    }
}
