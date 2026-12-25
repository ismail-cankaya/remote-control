package io.rcontrol.agent.server

import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.ErrorResponse
import io.rcontrol.agent.protocol.Response
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.nio.file.Path
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

class AgentServerTest {
    @TempDir
    lateinit var dir: Path

    private var server: AgentServer? = null

    @AfterEach
    fun tearDown() = runBlocking { server?.stop() ?: Unit }

    private val identity = Identity("dev-1", "Telefonum", appVersion = "0.4.0")

    private fun start(
        helloTimeout: Duration = 10.seconds,
        tokens: Map<String, String> = emptyMap(),
        router: Router = Router { _, _ -> JsonObject(mapOf("ok" to JsonPrimitive(true))) },
        activity: io.rcontrol.agent.transfer.ActivityTracker? = null,
        pingPeriod: Duration = 15.seconds,
    ): TestWs = runBlocking {
        val key = FileKeyMaterial.loadOrCreate(dir, "Telefonum")
        val s = AgentServer(
            ServerConfig(host = "127.0.0.1", port = 0, helloTimeout = helloTimeout, pingPeriod = pingPeriod),
            key,
            HelloHandler({ identity }, { tokens[it]?.let(::HelloClient) }),
            router,
            files = null,
            activity = activity,
        )
        server = s
        val port = s.start()
        TestWs(pinnedClient(key.fingerprint), "wss://127.0.0.1:$port/ws")
    }

    @Test
    fun `silently dropped controller releases wake lock after ping timeout`() {
        val activity = io.rcontrol.agent.transfer.RefCountedActivity({}, {})
        val ws = start(tokens = mapOf("tok" to "c1"), activity = activity, pingPeriod = 300.milliseconds)
        val port = ws.url.substringAfterLast(':').substringBefore('/').toInt()
        val key = FileKeyMaterial.loadOrCreate(dir, "Telefonum")
        SilentWs(key.fingerprint, port).use { silent ->
            silent.hello("tok")
            var deadline = System.currentTimeMillis() + 3000
            while (activity.active != 1 && System.currentTimeMillis() < deadline) Thread.sleep(20)
            assertEquals(1, activity.active)
            // Kumanda artık yanıt vermiyor (FIN yok): ping zaman aşımı bağlantıyı kapatmalı.
            deadline = System.currentTimeMillis() + 5000
            while (activity.active != 0 && System.currentTimeMillis() < deadline) Thread.sleep(20)
            assertEquals(0, activity.active)
            assertEquals(0, server!!.pairedCount.value)
        }
    }

    @Test
    fun `paired connection keeps device awake until it closes`() {
        val activity = io.rcontrol.agent.transfer.RefCountedActivity({}, {})
        val unpaired = start(tokens = mapOf("tok" to "c1"), activity = activity)
        unpaired.hello()
        assertEquals(0, activity.active) // eşleşmemiş bağlantı uyanık tutmaz
        val ws = TestWs(unpaired.client, unpaired.url)
        assertEquals(0, server!!.pairedCount.value)
        ws.hello(token = "tok")
        assertEquals(1, activity.active)
        assertEquals(1, server!!.pairedCount.value) // bildirimdeki "N bağlı cihaz"
        ws.closeClient()
        val deadline = System.currentTimeMillis() + 3000
        while (activity.active != 0 && System.currentTimeMillis() < deadline) Thread.sleep(20)
        assertEquals(0, activity.active)
        assertEquals(0, server!!.pairedCount.value)
    }

    @Test
    fun `first message must be hello`() {
        val ws = start()
        ws.call("device.info")
        val m = ws.next() as ErrorResponse
        assertEquals(ErrorCodes.INVALID_MESSAGE, m.error.code)
        ws.awaitClosed()
    }

    @Test
    fun `hello timeout closes after timeout`() {
        val ws = start(helloTimeout = 300.milliseconds)
        ws.awaitClosed(3000)
        assertTrue(ws.messages.isEmpty())
    }

    @Test
    fun `unsupported version`() {
        val ws = start()
        val m = ws.hello(version = 2) as ErrorResponse
        assertEquals(ErrorCodes.UNSUPPORTED_VERSION, m.error.code)
        ws.awaitClosed()
    }

    @Test
    fun `oversized message closes`() {
        val ws = start()
        ws.hello()
        ws.send("x".repeat((1 shl 20) + 1))
        ws.awaitClosed()
    }

    @Test
    fun `unpaired call is unauthorized`() {
        val ws = start()
        ws.hello()
        ws.call("device.info")
        assertEquals(ErrorCodes.UNAUTHORIZED, (ws.next() as ErrorResponse).error.code)
        // Bağlantı açık kalır: eşleştirme denenebilir.
        ws.call("pairing.claim", """{"secret":"x"}""")
        assertTrue(ws.next() is Response)
    }

    @Test
    fun `hello returns identity and paired=false`() {
        val ws = start()
        val r = (ws.hello() as Response).result.jsonObject
        assertEquals(1, r["protocolVersion"]!!.jsonPrimitive.int)
        assertEquals("dev-1", r["deviceId"]!!.jsonPrimitive.content)
        assertEquals("Telefonum", r["deviceName"]!!.jsonPrimitive.content)
        assertEquals("android", r["platform"]!!.jsonPrimitive.content)
        assertEquals("0.4.0", r["appVersion"]!!.jsonPrimitive.content)
        assertFalse(r["paired"]!!.jsonPrimitive.boolean)
        assertNull(r["tokenRejected"])
    }

    @Test
    fun `valid token pairs and unknown token is rejected`() {
        val ws = start(tokens = mapOf("good" to "client-7"), router = Router { c, _ -> JsonPrimitive(c.clientId) })
        val r = (ws.hello(token = "good") as Response).result.jsonObject
        assertTrue(r["paired"]!!.jsonPrimitive.boolean)
        ws.call("device.info")
        assertEquals("client-7", (ws.next() as Response).result.jsonPrimitive.content)

        val ws2 = TestWs(pinnedClient(FileKeyMaterial.loadOrCreate(dir, "x").fingerprint), ws.ws.request().url.toString())
        val r2 = (ws2.hello(token = "bad") as Response).result.jsonObject
        assertFalse(r2["paired"]!!.jsonPrimitive.boolean)
        assertTrue(r2["tokenRejected"]!!.jsonPrimitive.boolean)
    }

    @Test
    fun `router error becomes error response and connection stays open`() {
        val ws = start(tokens = mapOf("t" to "c"), router = Router { _, req ->
            throw RpcException(ErrorCodes.INVALID_PARAMS, "kötü: ${req.method}")
        })
        ws.hello(token = "t")
        ws.call("x.y")
        assertEquals(ErrorCodes.INVALID_PARAMS, (ws.next() as ErrorResponse).error.code)
        ws.call("x.z")
        assertEquals(ErrorCodes.INVALID_PARAMS, (ws.next() as ErrorResponse).error.code)
    }

    @Test
    fun `stop frees the port for restart`() {
        val ws = start()
        ws.hello()
        val port = ws.ws.request().url.port
        runBlocking {
            server!!.stop()
            val key = FileKeyMaterial.loadOrCreate(dir, "Telefonum")
            val again = AgentServer(ServerConfig("127.0.0.1", port), key, HelloHandler({ identity }, { null }), Router { _, _ -> JsonPrimitive(1) }, null)
            server = again
            assertEquals(port, again.start())
        }
    }
}
