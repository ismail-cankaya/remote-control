package io.rcontrol.agent.quick

import io.rcontrol.agent.identity.FileKeyMaterial
import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.AgentServer
import io.rcontrol.agent.server.HelloHandler
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.ServerConfig
import io.rcontrol.agent.store.Sealer
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.io.TempDir
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.nio.file.Path
import java.util.Collections

class QuickClientTest {
    @TempDir
    lateinit var dir: Path
    private lateinit var server: AgentServer
    private lateinit var target: QuickTarget
    private val calls: MutableList<String> = Collections.synchronizedList(mutableListOf())

    @Volatile
    private var muted = false

    /** `balance.get` yanıtı ve verilen kişi. */
    @Volatile
    private var balance = """{"accounts": [{"sid": "s", "current": true, "shared": true, "child": "off", "profile": ""}]}"""

    @Volatile
    private var given: String? = null

    /** Metot bilgisayarda çalışmadan önce. */
    @Volatile
    private var before: suspend (String) -> Unit = {}

    @BeforeEach
    fun start() = runBlocking {
        val key = FileKeyMaterial.loadOrCreate(dir, "pc")
        server = AgentServer(
            ServerConfig(host = "127.0.0.1", port = 0),
            key,
            HelloHandler({ Identity("pc", "Ev", appVersion = "1.15.3") }, { t -> io.rcontrol.agent.server.HelloClient("c1").takeIf { t == "tok" } }),
            Router { _, req ->
                before(req.method)
                calls.add(req.method)
                if (req.method == "audio.mute") muted = req.params!!.getValue("muted").jsonPrimitive.boolean
                if (req.method == "balance.childOn") given = req.params?.get("profile")?.jsonPrimitive?.content
                if (req.method == "balance.get") return@Router Json.parseToJsonElement(balance)
                JsonObject(if (req.method == "power.lock") emptyMap<String, JsonElement>() else mapOf("volume" to JsonPrimitive(30), "muted" to JsonPrimitive(muted)))
            },
            files = null,
        )
        val port = server.start()
        target = QuickTarget(
            "pc", "Ev", listOf("127.0.0.1" to port), key.fingerprint.joinToString("") { "%02x".format(it) }, "tok",
        )
    }

    @AfterEach
    fun stop() = runBlocking { server.stop() }

    private fun run(
        action: QuickAction = QuickAction.LOCK, t: QuickTarget = target, limitMs: Long = 8_000,
        reachable: (Pair<String, Int>) -> Boolean = { true }, tunnel: (String) -> Int = { throw IOException() },
    ) = QuickClient(t, "2.1.0", limitMs, reachable, tunnel).run(action)

    @Test
    fun `kilitler, sesi durumuna gore kapatir ve acar`() {
        assertEquals(QuickResult.LOCKED, run())
        assertEquals(listOf("power.lock"), calls)
        assertEquals(QuickResult.MUTED, run(QuickAction.MUTE))
        assertTrue(muted)
        assertEquals(QuickResult.UNMUTED, run(QuickAction.MUTE))
        assertEquals(listOf("power.lock", "audio.get", "audio.mute", "audio.get", "audio.mute"), calls)
    }

    @Test
    fun `kisi yoksa ya da tekse sormadan verir`() {
        assertEquals(QuickResult.CHILD, run(QuickAction.CHILD))
        assertNull(given)
        balance = balanceOf("off", "Ada")
        assertEquals(QuickResult.CHILD, run(QuickAction.CHILD))
        assertEquals("child:1", given)
        assertEquals(listOf("balance.get", "balance.childOn", "balance.get", "balance.childOn"), calls)
    }

    @Test
    fun `birden cok kisi varsa sorar, secilene verir`() {
        balance = balanceOf("off", "Ada", "Efe")
        val c = QuickClient(target, "7.1.0", reachable = { true })
        assertEquals(QuickResult.CHOOSE, c.run(QuickAction.CHILD))
        assertEquals(listOf(QuickPerson("child:1", "Ada"), QuickPerson("child:2", "Efe")), c.people)
        assertEquals(listOf("balance.get"), calls)
        assertEquals(QuickResult.CHILD, QuickClient(target, "7.1.0", reachable = { true }).run(QuickAction.CHILD, "child:2"))
        assertEquals("child:2", given)
    }

    @Test
    fun `verilmisse ve kurulmamissa istek gitmez`() {
        balance = balanceOf("on", "Ada", "Efe")
        assertEquals(QuickResult.ALREADY_GIVEN, run(QuickAction.CHILD))
        balance = balanceOf("always", "Ada", "Efe")
        assertEquals(QuickResult.NO_CHILD_MODE, run(QuickAction.CHILD))
        balance = "{}"
        assertEquals(QuickResult.NO_CHILD_MODE, run(QuickAction.CHILD))
        assertTrue("balance.childOn" !in calls)
    }

    private fun balanceOf(child: String, vararg names: String) = names.withIndex().joinToString(
        prefix = """{"accounts": [{"sid": "s", "name": "EV\\baba", "current": true, "shared": true, "child": "$child", "profile": ""},""", postfix = "]}",
    ) { (i, n) -> """{"sid": "child:${i + 1}", "name": "$n", "kid": true}""" }

    @Test
    fun `yanlis parmak izinde ve silinmis eslesmede istek gitmez`() {
        assertEquals(QuickResult.WRONG_IDENTITY, run(t = target.copy(fingerprint = "00".repeat(32))))
        assertEquals(QuickResult.UNPAIRED, run(t = target.copy(token = "eski")))
        assertEquals(emptyList<String>(), calls)
    }

    @Test
    fun `oturum yoksa ve ajan reddederse soyler`() {
        before = { throw RpcException(ErrorCodes.UNAVAILABLE, "oturum yok") }
        assertEquals(QuickResult.NO_SESSION, run())
        assertEquals(QuickResult.NO_CHILD_MODE, run(QuickAction.CHILD))
        before = { throw RpcException(ErrorCodes.INTERNAL, "x") }
        assertEquals(QuickResult.FAILED, run(QuickAction.MUTE))
    }

    @Test
    fun `calisan adresi bulur, bozuk ve yabanci adresi atlar`() {
        val good = target.hosts.single()
        val hosts = listOf("bozuk adres" to 1, "10.255.255.1" to 1, good)
        assertEquals(QuickResult.LOCKED, run(t = target.copy(hosts = hosts), reachable = {
            if (it == good) Thread.sleep(300) // bozuk adres önce denensin
            it == good || it.first == "bozuk adres"
        }))
        assertEquals(1, calls.size)
    }

    @Test
    fun `sure dolunca biter ve is sonradan yapilmaz`() {
        // Bağlantıyı kabul edip hiç yanıt vermeyen kapı.
        ServerSocket(0, 5, InetAddress.getByName("127.0.0.1")).use { silent ->
            val began = System.nanoTime()
            assertEquals(QuickResult.UNREACHABLE, run(t = target.copy(hosts = listOf("127.0.0.1" to silent.localPort)), limitMs = 500))
            assertTrue((System.nanoTime() - began) / 1_000_000 < 3_000)
        }
        // Sesin durumu geç gelir: kapatma isteği artık gönderilmez.
        before = { delay(900) }
        assertEquals(QuickResult.UNREACHABLE, run(QuickAction.MUTE, limitMs = 600))
        Thread.sleep(1_200)
        assertTrue("audio.mute" !in calls)
        assertEquals(QuickResult.NO_ANSWER, run(limitMs = 600))
    }

    @Test
    fun `ag yoksa Bluetooth'tan dener, gec acilan kopruyu kullanmaz`() {
        val port = target.hosts.single().second
        val bt = target.copy(bluetoothAddress = "AA")
        assertEquals(QuickResult.LOCKED, run(t = bt, reachable = { false }, tunnel = { assertEquals("AA", it); port }))
        assertEquals(QuickResult.UNREACHABLE, run(t = bt, reachable = { false }))
        assertEquals(QuickResult.UNREACHABLE, run(t = bt, reachable = { false }, tunnel = { throw SecurityException() }))
        // Yoklama takılsa da Bluetooth'a süre kalır.
        assertEquals(QuickResult.LOCKED, run(t = bt, limitMs = 4_000, reachable = { Thread.sleep(6_000); false }, tunnel = { port }))
        calls.clear()
        assertEquals(
            QuickResult.UNREACHABLE,
            run(t = bt, limitMs = 300, reachable = { false }, tunnel = { Thread.sleep(700); port }),
        )
        Thread.sleep(700)
        assertEquals(emptyList<String>(), calls)
        // Ağ varken köprü açılmaz.
        assertEquals(QuickResult.LOCKED, run(t = bt, tunnel = { error("açılmamalı") }))
    }

    @Test
    fun `tek bilgisayar saklanir, eslesme silinince silinir`() {
        val plain = object : Sealer {
            override fun seal(plain: ByteArray) = plain
            override fun open(sealed: ByteArray) = sealed
        }
        val file = dir.resolve("quick.bin").toFile()
        val store = QuickStore(file, plain)
        store.choose(target.copy(clientId = "c1", clientName = "Telefon"))
        store.choose(target.copy(deviceId = "pc2", clientId = "c1", clientName = "Telefon"))
        assertEquals(listOf("pc2"), store.list().map { it.deviceId })
        store.sync(listOf(target, target.copy(deviceId = "pc2", token = "yeni")))
        assertEquals("yeni" to "c1", store.target()!!.let { it.token to it.clientId })
        store.sync(listOf(target))
        assertNull(store.target())
        assertEquals(false, file.exists())
        store.choose(target)
        store.choose(null)
        assertNull(store.target())
    }
}
