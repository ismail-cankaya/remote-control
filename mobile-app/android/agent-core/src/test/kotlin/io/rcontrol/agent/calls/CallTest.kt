package io.rcontrol.agent.calls

import io.rcontrol.agent.device.Permissions
import io.rcontrol.agent.device.capabilities
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.protocol.Message
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNotEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.util.concurrent.CopyOnWriteArrayList

private const val OWN = "io.rcontrol.mobile"

private fun incoming(
    key: String = "k", caller: String = "gizli-arayan", pkg: String = "com.dialer", category: String? = "call",
    callType: Int? = null, fullScreen: Boolean = true, chronometer: Boolean = false, inCall: Boolean = false,
    secret: Boolean = false, summary: Boolean = false, actions: Set<CallAction> = emptySet(),
) = CallNotice(key, pkg, "Telefon", caller, 1_000, category, callType, fullScreen, chronometer, inCall, secret, summary, actions)

private class FakePort : CallPort {
    @Volatile var s = CallSettings(true)
    @Volatile var open: List<CallNotice> = emptyList()
    @Volatile var works = true

    /** Zilin durumu: true susuk. */
    @Volatile var quiet = false
    @Volatile var silences = 0
    override fun settings() = s
    override fun active() = open
    override fun silence(): Boolean {
        silences++
        if (works) quiet = true
        return works
    }
    val acted = CopyOnWriteArrayList<Pair<String, CallAction>>()
    override fun act(key: String, action: CallAction): Boolean {
        if (works) acted += key to action
        return works
    }
    override fun restore() { quiet = false }
}

private class Client(id: String, gate: CompletableDeferred<Unit>? = null) {
    val events = CopyOnWriteArrayList<Event>()
    @Volatile var closed: String? = null
    val conn = ConnectionContext({ m: Message -> gate?.await(); events += m as Event }, { closed = it }).apply { markPaired(id) }

    fun seen() = events.map {
        val d = it.data!!
        if (it.event == "call.ended") "ended" else
            d["caller"]!!.jsonPrimitive.content + if (d["silenced"]!!.jsonPrimitive.boolean) ":susuk" else ""
    }

    fun id(i: Int) = events[i].data!!["id"]!!.jsonPrimitive.content
}

private fun eventually(what: String, f: () -> Boolean) {
    val end = System.nanoTime() + 5_000_000_000
    while (!f()) {
        check(System.nanoTime() < end) { "beklenen olmadı: $what" }
        Thread.sleep(5)
    }
}

class CallTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val port = FakePort()
    private val hub = CallHub(port, OWN, scope, graceMs = 150)
    private var perms = Permissions(true, true, true, true, true, notificationAccess = true, callSharing = true)
    private val c = Client("c")

    private fun router(h: CallHub? = hub) =
        CallRouter(h, { perms }, Router { _, r -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, r.method) })

    @AfterEach
    fun stop() = scope.cancel()

    private fun call(c: Client, method: String, params: String = "{}", h: CallHub? = hub): JsonObject = runBlocking {
        router(h).handle(c.conn, Request(1, "call.$method", Json.parseToJsonElement(params).jsonObject)).jsonObject
    }

    private fun subscribe(c: Client) = call(c, "subscribe", """{"on":true}""")["calls"]!!.jsonArray.map { it.jsonObject }

    private fun silence(id: String) = call(c, "silence", """{"id":"$id"}""")

    private fun refused(method: String, params: String = "{}") =
        runCatching { call(c, method, params) }.exceptionOrNull() as? RpcException ?: throw AssertionError("hata beklenirdi: $method")

    private fun reason(e: RpcException) = (e.data as JsonObject)["reason"]!!.jsonPrimitive.content

    @Test
    fun `only a ringing call counts`() {
        assertTrue(incoming().ringing())
        assertTrue(incoming(category = null, callType = 1, fullScreen = false).ringing())
        for (
            n in listOf(
                incoming(fullScreen = false), // süren görüşme
                incoming(chronometer = true),
                incoming(callType = 2), // arama biçimi: süren
                incoming(callType = 3), // eleniyor
                incoming(category = "alarm"), // çalar saat de tam ekran ister
                incoming(category = "missed_call", fullScreen = false),
                incoming(category = null),
                incoming(summary = true),
            )
        ) assertFalse(n.ringing())
    }

    @Test
    fun `private own and muted calls stay on the phone`() {
        port.s = CallSettings(true, muted = setOf("com.muted"))
        subscribe(c)
        hub.posted(incoming("a", secret = true))
        hub.posted(incoming("b", pkg = OWN))
        hub.posted(incoming("c", pkg = "com.muted"))
        hub.posted(incoming(""))
        hub.posted(incoming("ok", caller = "Ayşe"))
        eventually("ok") { c.events.isNotEmpty() }
        assertEquals(listOf("Ayşe"), c.seen())
    }

    @Test
    fun `call rings updates and ends`() {
        subscribe(c)
        hub.posted(incoming(caller = "0555"))
        hub.posted(incoming(caller = "0555")) // değişmedi: gitmez
        hub.posted(incoming(caller = "Ayşe")) // ad sonradan bulundu
        hub.removed("k")
        hub.removed("yok")
        eventually("bitti") { c.events.size == 3 }
        assertEquals(listOf("0555", "Ayşe", "ended"), c.seen())
        assertEquals(1, (0..2).map(c::id).toSet().size)
        assertEquals(0, port.silences)
    }

    @Test
    fun `answering ends the call at once and restores the ringer`() {
        for (answered in listOf(
            incoming(callType = 2, fullScreen = false), incoming(chronometer = true, fullScreen = false),
            incoming(inCall = true, fullScreen = false),
        )) {
            val c = Client("c")
            subscribe(c)
            hub.posted(incoming())
            eventually("çaldı") { c.events.size == 1 }
            silence(c.id(0))
            assertTrue(port.quiet)
            hub.posted(answered)
            assertFalse(port.quiet)
            eventually("bitti") { c.events.size == 3 }
            assertEquals("ended", c.seen().last())
            hub.unsubscribe(c.conn)
        }
    }

    @Test
    fun `quieter notification of a ringing call is still that call`() {
        subscribe(c)
        hub.posted(incoming())
        eventually("çaldı") { c.events.size == 1 }
        silence(c.id(0))
        // Arama ekranı açıldı: tam ekran isteği ve kategori kalktı.
        hub.posted(incoming(category = null, fullScreen = false))
        // Kaldırıp yeni anahtarla yeniden kurdu.
        hub.removed("k")
        hub.posted(incoming("k2"))
        Thread.sleep(300)
        assertTrue(port.quiet)
        assertEquals(listOf("gizli-arayan", "gizli-arayan:susuk"), c.seen())
        // Cevapsız arama bildirimi çalan arama değildir.
        hub.removed("k2")
        hub.posted(incoming("k3", category = "missed_call", fullScreen = false))
        eventually("bitti") { c.seen().last() == "ended" }
        assertFalse(port.quiet)
    }

    @Test
    fun `silence is per call and the next call rings`() {
        subscribe(c)
        hub.posted(incoming(caller = "A"))
        eventually("A") { c.events.size == 1 }
        silence(c.id(0))
        silence(c.id(0)) // ikinci kez etkisiz
        assertEquals(1, port.silences)
        hub.removed("k")
        // Telefon uygulaması aynı anahtarı kullanır; beklemeden başkası aradı.
        hub.posted(incoming(caller = "B"))
        assertFalse(port.quiet)
        eventually("B") { c.events.size == 4 }
        assertEquals(listOf("A", "A:susuk", "ended", "B"), c.seen())
        assertNotEquals(c.id(0), c.id(3))
        val e = refused("silence", """{"id":"${c.id(0)}"}""")
        assertEquals(ErrorCodes.CONFLICT, e.code)
        assertFalse(port.quiet)
    }

    @Test
    fun `new notification posted before the old one is cancelled loses no call`() {
        subscribe(c)
        hub.posted(incoming("k"))
        hub.posted(incoming("k2"))
        hub.removed("k")
        hub.posted(incoming("k2"))
        eventually("eskisi bitti") { c.events.size == 3 }
        assertEquals(c.id(0), c.id(2))
        hub.removed("k2")
        eventually("yenisi bitti") { c.events.size == 4 }
        assertEquals(c.id(1), c.id(3))
        assertEquals(listOf("ended", "ended"), c.seen().drop(2))
    }

    @Test
    fun `call waiting survives its updates`() {
        subscribe(c)
        hub.posted(incoming(caller = "0555", inCall = true))
        hub.posted(incoming(caller = "Ayşe", inCall = true, fullScreen = false))
        eventually("ad") { c.events.size == 2 }
        assertEquals(listOf("0555", "Ayşe"), c.seen())
        assertEquals(c.id(0), c.id(1))
        hub.posted(incoming(inCall = true, chronometer = true))
        eventually("bitti") { c.seen().last() == "ended" }
    }

    @Test
    fun `silence works while the notification is being rebuilt`() {
        subscribe(c)
        hub.posted(incoming())
        eventually("çaldı") { c.events.size == 1 }
        hub.removed("k")
        silence(c.id(0))
        hub.posted(incoming("k2"))
        assertTrue(port.quiet)
        hub.removed("k2")
        eventually("bitti") { c.seen().last() == "ended" }
        assertFalse(port.quiet)
    }

    @Test
    fun `two calls at once share the ringer`() {
        subscribe(c)
        hub.posted(incoming("a", caller = "A"))
        hub.posted(incoming("b", caller = "B", pkg = "com.chat"))
        eventually("ikisi") { c.events.size == 2 }
        silence(c.id(0))
        eventually("ikisi susuk") { c.events.size == 4 }
        assertEquals(listOf("A", "B", "A:susuk", "B:susuk"), c.seen())
        hub.removed("a")
        eventually("A bitti") { c.events.size == 5 }
        assertTrue(port.quiet) // B hâlâ çalıyor
        hub.removed("b")
        eventually("B bitti") { c.events.size == 6 }
        assertFalse(port.quiet)
    }

    @Test
    fun `failed silence is reported and can be retried`() {
        subscribe(c)
        hub.posted(incoming())
        eventually("çaldı") { c.events.size == 1 }
        port.works = false
        val e = refused("silence", """{"id":"${c.id(0)}"}""")
        assertEquals(ErrorCodes.UNAVAILABLE, e.code)
        assertEquals("not_silenced", reason(e))
        port.works = true
        silence(c.id(0))
        assertTrue(port.quiet)
        assertEquals(ErrorCodes.INVALID_PARAMS, refused("silence").code)
    }

    @Test
    fun `reconnecting client gets the ringing call`() {
        subscribe(c)
        hub.posted(incoming())
        eventually("çaldı") { c.events.size == 1 }
        c.conn.fireClosed()
        silence(c.id(0)) // başka kumanda sürdürür
        val again = Client("c")
        val now = subscribe(again).single()
        assertEquals(c.id(0), now["id"]!!.jsonPrimitive.content)
        assertTrue(now["silenced"]!!.jsonPrimitive.boolean)
        assertEquals("1970-01-01T00:00:01Z", now["time"]!!.jsonPrimitive.content)
        hub.removed("k")
        eventually("bitti") { again.events.size == 1 }
        assertFalse(port.quiet) // bağlantı kopsa da zil geri gelir
        assertEquals(1, c.events.size)
        assertTrue(subscribe(Client("d")).isEmpty())
    }

    @Test
    fun `turning sharing off ends calls and subscriptions`() {
        subscribe(c)
        hub.posted(incoming())
        eventually("çaldı") { c.events.size == 1 }
        silence(c.id(0))
        port.s = CallSettings(false)
        port.open = listOf(incoming())
        hub.refresh()
        assertFalse(port.quiet)
        eventually("bitti") { c.seen().last() == "ended" }
        hub.posted(incoming("x"))
        port.s = CallSettings(true)
        hub.posted(incoming("y"))
        Thread.sleep(50)
        assertEquals(3, c.events.size) // yeniden abone olmadan gelmez
    }

    @Test
    fun `refresh syncs with the phone and undoes a leftover silence`() {
        port.quiet = true // süreç susturulmuşken ölmüş
        port.open = listOf(incoming("a", caller = "A"), incoming("b", callType = 2))
        subscribe(c)
        hub.refresh()
        assertFalse(port.quiet)
        eventually("A") { c.events.size == 1 }
        silence(c.id(0))
        hub.refresh() // hâlâ çalıyor: susuk kalır
        assertTrue(port.quiet)
        port.open = emptyList() // dinleyici koptu
        hub.refresh()
        assertFalse(port.quiet)
        eventually("bitti") { c.seen() == listOf("A", "A:susuk", "ended") }
    }

    @Test
    fun `a call whose end is never seen expires`() {
        val hub = CallHub(port, OWN, scope, graceMs = 10, maxRingMs = 100)
        hub.subscribe(c.conn)
        hub.posted(incoming())
        eventually("çaldı") { c.events.size == 1 }
        hub.silence(c.id(0))
        eventually("süre doldu") { c.seen().last() == "ended" }
        assertFalse(port.quiet)
    }

    @Test
    fun `answer and decline need their own switch`() {
        subscribe(c)
        val both = CallAction.entries.toSet()
        hub.posted(incoming("a", actions = both))
        eventually("çaldı") { c.events.size == 1 }
        val id = c.id(0)
        assertNull(c.events[0].data!!["actions"]) // anahtar kapalı: düğme görünmez
        assertEquals("call_actions_not_allowed", reason(refused("answer", """{"id":"$id"}""")))
        assertTrue(port.acted.isEmpty())

        port.s = CallSettings(true, actions = true)
        port.open = listOf(incoming("a", actions = both))
        hub.refresh()
        eventually("düğmeler") { c.events.size == 2 }
        assertEquals(listOf("answer", "decline"), c.events[1].data!!["actions"]!!.jsonArray.map { it.jsonPrimitive.content })
        call(c, "answer", """{"id":"$id"}""")
        call(c, "decline", """{"id":"$id"}""")
        assertEquals(listOf("a" to CallAction.ANSWER, "a" to CallAction.DECLINE), port.acted.toList())
        port.works = false
        assertEquals("not_done", reason(refused("answer", """{"id":"$id"}""")))
        port.works = true
        hub.posted(incoming("a", actions = setOf(CallAction.DECLINE)))
        assertEquals("not_done", reason(refused("answer", """{"id":"$id"}""")))
        assertEquals("ended", reason(refused("decline", """{"id":"yok"}""")))
    }

    @Test
    fun `revoked and slow clients`() {
        subscribe(c)
        hub.unsubscribeClient("c")
        val gate = CompletableDeferred<Unit>()
        val slow = Client("slow", gate)
        subscribe(slow)
        repeat(100) { hub.posted(incoming(caller = "n$it")) }
        eventually("yavaş kapandı") { slow.closed != null }
        assertTrue(c.events.isEmpty())
        gate.complete(Unit)
    }

    @Test
    fun `permissions are checked on every call`() {
        val calls = listOf("subscribe" to """{"on":true}""", "silence" to """{"id":"x"}""", "answer" to """{"id":"x"}""", "decline" to """{"id":"x"}""")
        assertEquals("available", capabilities(perms, calls = true)["call.incoming"])
        assertEquals("unsupported", capabilities(perms)["call.incoming"])
        perms = perms.copy(callSharing = false, notificationSharing = true) // bildirim paylaşımı yetmez
        for ((m, p) in calls) assertEquals("calls_not_allowed", reason(refused(m, p)))
        assertEquals("no_permission", capabilities(perms, calls = true)["call.incoming"])
        perms = perms.copy(callSharing = true, notificationAccess = false)
        for ((m, p) in calls) assertEquals("notification_access", reason(refused(m, p)))
        assertEquals("no_permission", capabilities(perms, calls = true)["call.incoming"])
        call(c, "subscribe", """{"on":false}""")
        assertEquals(ErrorCodes.INVALID_PARAMS, refused("subscribe").code)
        assertEquals(ErrorCodes.UNKNOWN_METHOD, refused("dial").code)
        assertEquals(
            ErrorCodes.UNKNOWN_METHOD,
            (runCatching { call(c, "silence", """{"id":"x"}""", null) }.exceptionOrNull() as RpcException).code,
        )
    }

    @Test
    fun `caller is not printed`() {
        assertFalse("gizli" in incoming().toString())
        assertNull(Permissions(true, true, true, true, true).takeIf { it.callSharing }) // varsayılan kapalı
    }
}
