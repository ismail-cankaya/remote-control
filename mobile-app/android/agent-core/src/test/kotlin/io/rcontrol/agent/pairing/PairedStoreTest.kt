package io.rcontrol.agent.pairing

import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorResponse
import io.rcontrol.agent.protocol.Response
import io.rcontrol.agent.server.AgentServer
import io.rcontrol.agent.server.HelloHandler
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.ServerConfig
import io.rcontrol.agent.server.TestWs
import io.rcontrol.agent.server.pinnedClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Files
import java.nio.file.Path
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Instant
import java.util.HexFormat

class PairedStoreTest {
    @TempDir
    lateinit var dir: Path

    private val t0 = Instant.parse("2026-12-17T10:00:00Z")

    @Test
    fun `store keeps only hash`() {
        val path = dir.resolve("paired.json")
        val store = JsonFilePairedStore(path)
        store.add(PairedClient("c-1", "Masaüstü", "windows", t0, t0), "gizli-token")
        val text = Files.readString(path)
        assertFalse(text.contains("gizli-token"))
        val hash = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest("gizli-token".toByteArray()))
        assertTrue(text.contains(hash))
        // Yeniden açılınca bulunur; yanlış token bulunmaz.
        val again = JsonFilePairedStore(path)
        assertEquals("c-1", again.findByToken("gizli-token")?.clientId)
        assertNull(again.findByToken("başka"))
        assertEquals(listOf("c-1"), again.list().map { it.clientId })
    }

    @Test
    fun `add replaces same client and revoke removes`() {
        val store = JsonFilePairedStore(dir.resolve("p.json"))
        store.add(PairedClient("c-1", "A", "android", t0, t0), "t1")
        store.add(PairedClient("c-1", "B", "android", t0, t0), "t2")
        assertNull(store.findByToken("t1"))
        assertEquals("B", store.findByToken("t2")?.name)
        assertTrue(store.revoke("c-1"))
        assertFalse(store.revoke("c-1"))
        assertTrue(store.list().isEmpty())
    }

    @Test
    fun `revoke closes open connection`() = runBlocking {
        val store = JsonFilePairedStore(dir.resolve("p.json"))
        store.add(PairedClient("c-1", "A", "android", t0, t0), "tok")
        val key = FileKeyMaterial.loadOrCreate(dir, "x")
        val session = PairingSession(key.fingerprint, { Instant.now() }, SecureRandom())
        val identity = Identity("dev-1", "Telefonum", appVersion = "0.4.0")
        val server = AgentServer(
            ServerConfig("127.0.0.1", 0), key,
            HelloHandler({ identity }, store::clientIdForToken),
            PairingRouter(session, store, { identity }, { Instant.now() }, Router { _, _ -> JsonObject(emptyMap()) }),
            null,
        )
        store.addRevokeListener { id -> server.closeClient(id) }
        val port = server.start()
        try {
            val ws = TestWs(pinnedClient(key.fingerprint), "wss://127.0.0.1:$port/ws")
            assertTrue((ws.hello(token = "tok") as Response).result.jsonObject["paired"]!!.jsonPrimitive.boolean)
            val admin = AdminApi(session, store, { identity }, key.fingerprint, { "192.168.1.5" }, port)
            val list = admin.call("admin.devices.list", JsonObject(emptyMap())).jsonObject["devices"]!!.jsonArray
            assertEquals("c-1", list.single().jsonObject["clientId"]!!.jsonPrimitive.content)
            admin.call("admin.devices.revoke", JsonObject(mapOf("clientId" to JsonPrimitive("c-1"))))
            assertNotNull(ws.awaitClosed())
        } finally {
            server.stop()
        }
    }

    @Test
    fun `claim over websocket pairs the same connection`() = runBlocking {
        val store = JsonFilePairedStore(dir.resolve("p.json"))
        val key = FileKeyMaterial.loadOrCreate(dir, "x")
        val session = PairingSession(key.fingerprint, { Instant.now() }, SecureRandom())
        val identity = Identity("dev-1", "Telefonum", appVersion = "0.4.0")
        val server = AgentServer(
            ServerConfig("127.0.0.1", 0), key,
            HelloHandler({ identity }, store::clientIdForToken),
            PairingRouter(session, store, { identity }, { Instant.now() }, Router { c, _ -> JsonPrimitive(c.clientId) }),
            null,
        )
        val port = server.start()
        try {
            val admin = AdminApi(session, store, { identity }, key.fingerprint, { "192.168.1.5" }, port)
            val offer = admin.call("admin.pairing.start", JsonObject(emptyMap())).jsonObject
            val uri = offer["qrUri"]!!.jsonPrimitive.content
            assertTrue(uri.startsWith("rcontrol://pair?v=1&host=192.168.1.5&port=$port&id=dev-1&fp="), uri)
            val secret = uri.substringAfter("&s=").substringBefore("&")
            val ws = TestWs(pinnedClient(key.fingerprint), "wss://127.0.0.1:$port/ws")
            ws.hello()
            ws.call("device.info")
            assertTrue(ws.next() is ErrorResponse)
            ws.call("pairing.claim", """{"secret":"$secret","clientId":"c-9","clientName":"PC","platform":"windows"}""")
            val r = (ws.next() as Response).result.jsonObject
            assertEquals(43, r["token"]!!.jsonPrimitive.content.length)
            assertEquals("dev-1", r["deviceId"]!!.jsonPrimitive.content)
            ws.call("device.info")
            assertEquals("c-9", (ws.next() as Response).result.jsonPrimitive.content)
            assertEquals("c-9", store.findByToken(r["token"]!!.jsonPrimitive.content)?.clientId)
        } finally {
            server.stop()
        }
    }
}
