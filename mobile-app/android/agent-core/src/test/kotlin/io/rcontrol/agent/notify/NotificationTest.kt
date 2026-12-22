package io.rcontrol.agent.notify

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
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.util.concurrent.CopyOnWriteArrayList

private const val OWN = "io.rcontrol.mobile"

private fun note(
    key: String, pkg: String = "com.a", title: String = "gizli-baslik", text: String = "gizli-metin", time: Long = 1_000,
    silent: Boolean = false, clearable: Boolean = true, secret: Boolean = false, ongoing: Boolean = false,
    summary: Boolean = false, media: Boolean = false, category: String? = null, alertOnce: Boolean = false,
    actions: List<PhoneAction> = emptyList(),
) = PhoneNotification(key, pkg, "A", title, text, time, silent, clearable, secret, ongoing, summary, media, category, alertOnce, actions)

private class FakePort : NotificationPort {
    @Volatile var s = NotificationSettings(true)
    @Volatile var open: List<PhoneNotification> = emptyList()
    val cancelled = mutableListOf<String>()
    override fun settings() = s
    override fun active() = open
    override fun cancel(key: String) { cancelled += key }
    val acted = mutableListOf<String>()
    var failure: ActionFailure? = null
    override fun act(key: String, action: PhoneAction, text: String?) = failure.also { acted += "$key:${action.index}:$text" }
    override fun icon(packageName: String) = if (packageName == "com.big") ByteArray(40 shl 10) else byteArrayOf(1, 2)
}

private class Client(id: String, gate: CompletableDeferred<Unit>? = null) {
    val events = CopyOnWriteArrayList<Event>()
    @Volatile var closed: String? = null
    val conn = ConnectionContext({ m: Message -> gate?.await(); events += m as Event }, { closed = it }).apply { markPaired(id) }
    fun keys() = events.map { it.event.removePrefix("notification.") + ":" + it.data!!["key"]!!.jsonPrimitive.content }
}

private fun eventually(what: String, f: () -> Boolean) {
    val end = System.nanoTime() + 5_000_000_000
    while (!f()) {
        check(System.nanoTime() < end) { "beklenen olmadı: $what" }
        Thread.sleep(5)
    }
}

class NotificationTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val port = FakePort()
    private val hub = NotificationHub(port, OWN, scope)
    private var perms = Permissions(true, true, true, true, true, notificationSharing = true, notificationAccess = true)
    private val router = NotificationRouter(hub, { perms }, Router { _, r -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, r.method) })

    @AfterEach
    fun stop() = scope.cancel()

    private fun call(c: Client, method: String, params: String = "{}"): JsonObject = runBlocking {
        router.handle(c.conn, Request(1, "notification.$method", Json.parseToJsonElement(params).jsonObject)).jsonObject
    }

    private fun error(c: Client, method: String, params: String = "{}") =
        runCatching { call(c, method, params) }.exceptionOrNull() as? RpcException ?: error("hata beklenirdi: $method")

    private fun reason(e: RpcException) = (e.data as JsonObject)["reason"]!!.jsonPrimitive.content

    private fun keys(c: Client) = call(c, "list")["items"]!!.jsonArray.map { it.jsonObject["key"]!!.jsonPrimitive.content }

    @Test
    fun `only shareable notifications leave the phone`() {
        port.s = NotificationSettings(true, muted = setOf("com.muted"))
        val c = Client("c")
        hub.subscribe(c.conn)
        listOf(
            note("secret", secret = true), note("ongoing", ongoing = true), note("summary", summary = true),
            note("media", media = true), note("progress", category = "progress"), note("call", category = "call"),
            note("own", pkg = OWN), note("muted", pkg = "com.muted"), note("k".repeat(3000)), note(""),
        ).forEach(hub::posted)
        hub.posted(note("ok", category = "msg"))
        eventually("ok") { c.events.isNotEmpty() }
        assertEquals(listOf("posted:ok"), c.keys())
        assertEquals(listOf("ok"), keys(c))
    }

    @Test
    fun `reply only when allowed and unchanged`() {
        val c = Client("c")
        val n = note("k", title = "Ayşe", actions = listOf(PhoneAction(0, "", false), PhoneAction(1, "Yanıtla", true), PhoneAction(2, "Okundu", false)))
        port.open = listOf(n)
        hub.posted(n)
        fun actions() = call(c, "list")["items"]!!.jsonArray[0].jsonObject["actions"]?.jsonArray?.size
        fun p(title: String = "Ayşe", index: Int = 1, label: String = "Yanıtla", text: String? = "olur") =
            """{"key":"k","title":"$title","index":$index,"label":"$label"${if (text == null) "" else ",\"text\":\"$text\""}}"""
        assertNull(actions()) // varsayılan kapalı
        assertEquals("actions_not_allowed", reason(error(c, "action", p())))
        port.s = NotificationSettings(true, actions = true)
        hub.refresh()
        assertEquals(2, actions()) // adsız düğme gitmez
        call(c, "action", p())
        call(c, "action", p(index = 2, label = "Okundu", text = null))
        assertEquals(listOf("k:1:olur", "k:2:null"), port.acted)
        for (bad in listOf(p(title = "Ali"), p(index = 2), p(label = "Sil"), p().replace("\"k\"", "\"yok\""))) {
            assertEquals("changed", reason(error(c, "action", bad)), bad)
        }
        for (bad in listOf(p(text = null), p(text = " "), p(text = "x".repeat(4001)), p(index = 2, label = "Okundu"))) {
            assertEquals(ErrorCodes.INVALID_PARAMS, error(c, "action", bad).code)
        }
        port.failure = ActionFailure.LOCKED
        assertEquals("locked", reason(error(c, "action", p())))
        port.s = NotificationSettings(true)
        hub.refresh()
        assertNull(actions())
        assertEquals(3, port.acted.size)
    }

    @Test
    fun `update remove and quiet rules`() {
        val c = Client("c")
        hub.subscribe(c.conn)
        hub.posted(note("k", alertOnce = true))
        eventually("1") { c.events.size == 1 }
        assertFalse(c.events[0].data!!["silent"]!!.jsonPrimitive.boolean)
        hub.posted(note("k", text = "yeni", alertOnce = true))
        eventually("2") { c.events.size == 2 }
        assertTrue(c.events[1].data!!["silent"]!!.jsonPrimitive.boolean)
        hub.posted(note("k", text = "yeni", time = 5_000, alertOnce = true)) // içerik aynı: gitmez
        hub.posted(note("k", ongoing = true)) // artık paylaşılmaz: kalkar
        hub.removed("k") // ikinci kez olay yok
        hub.posted(note("son"))
        eventually("son") { c.keys().last() == "posted:son" }
        assertEquals(listOf("posted:k", "posted:k", "removed:k", "posted:son"), c.keys())
    }

    @Test
    fun `refresh syncs silently and disabling ends subscription`() {
        val c = Client("c")
        hub.subscribe(c.conn)
        hub.posted(note("a"))
        eventually("a") { c.events.size == 1 }
        port.open = listOf(note("b"), note("gizli", secret = true))
        hub.refresh()
        eventually("b") { c.events.size == 3 }
        assertEquals(listOf("posted:a", "removed:a", "posted:b"), c.keys())
        assertTrue(c.events[2].data!!["silent"]!!.jsonPrimitive.boolean)
        port.s = NotificationSettings(true, muted = setOf("com.a"))
        hub.refresh()
        eventually("mute") { c.keys().last() == "removed:b" }
        port.s = NotificationSettings(true)
        hub.refresh()
        eventually("unmute") { c.events.size == 5 }

        port.s = NotificationSettings(false)
        hub.refresh()
        eventually("kapandı") { c.events.size == 6 && c.keys().last() == "removed:b" }
        hub.posted(note("kapalıyken"))
        port.s = NotificationSettings(true)
        hub.posted(note("yeniden"))
        Thread.sleep(50)
        assertEquals(6, c.events.size) // yeniden abone olmadan gelmez
        assertEquals(listOf("yeniden"), keys(c))
    }

    @Test
    fun `no subscription no events and revoke ends it`() {
        val silent = Client("x")
        val a = Client("a")
        val b = Client("b")
        call(a, "subscribe", """{"on":true}""")
        call(a, "subscribe", """{"on":true}""") // ikinci kez: olay tekrarı yok
        call(b, "subscribe", """{"on":true}""")
        hub.posted(note("1"))
        eventually("1") { a.events.size == 1 && b.events.size == 1 }
        hub.unsubscribeClient("a")
        b.conn.fireClosed()
        hub.posted(note("2"))
        Thread.sleep(50)
        assertEquals(1, a.events.size)
        assertEquals(1, b.events.size)
        assertTrue(silent.events.isEmpty())
        call(b, "subscribe", """{"on":true}""") // kapanmış bağlantıya abonelik kalmaz
        hub.posted(note("3"))
        Thread.sleep(50)
        assertEquals(1, b.events.size)
    }

    @Test
    fun `slow client does not block others and is closed when queue fills`() {
        val gate = CompletableDeferred<Unit>()
        val slow = Client("slow", gate)
        val fast = Client("fast")
        hub.subscribe(slow.conn)
        hub.subscribe(fast.conn)
        repeat(2_000) { hub.posted(note("same", text = "t$it")) } // aynı anahtar birikmez
        eventually("fast") { fast.events.lastOrNull()?.data?.get("text")?.jsonPrimitive?.content == "t1999" }
        assertNull(slow.closed)
        repeat(300) { hub.posted(note("k$it")); Thread.sleep(1) }
        eventually("slow kapandı") { slow.closed != null }
        assertNull(fast.closed)
        gate.complete(Unit)
    }

    @Test
    fun `audible event survives silent update and refresh`() {
        val gate = CompletableDeferred<Unit>()
        val c = Client("c", gate)
        hub.subscribe(c.conn)
        hub.posted(note("ilk"))
        Thread.sleep(50) // "ilk" gönderimde bekliyor, sonrakiler kuyrukta
        hub.posted(note("k", alertOnce = true))
        hub.posted(note("k", text = "yeni", alertOnce = true))
        gate.complete(Unit)
        eventually("k") { c.events.size == 2 }
        assertEquals("yeni", c.events[1].data!!["text"]!!.jsonPrimitive.content)
        assertFalse(c.events[1].data!!["silent"]!!.jsonPrimitive.boolean)

        hub.posted(note("sesli"))
        port.open = listOf(note("sesli"))
        hub.refresh()
        val item = call(c, "list")["items"]!!.jsonArray.single().jsonObject
        assertFalse(item["silent"]!!.jsonPrimitive.boolean)
    }

    @Test
    fun `list is newest first and bounded`() {
        val c = Client("c")
        repeat(150) { hub.posted(note("k$it", time = it.toLong())) }
        val k = keys(c)
        assertEquals(100, k.size)
        assertEquals("k149", k.first())
        repeat(150) { hub.posted(note("k$it", text = "\u0001".repeat(4096), time = it.toLong())) }
        val r = call(c, "list")
        assertTrue(r.toString().toByteArray().size < (1 shl 20) - 4096)
        assertEquals("k149", r["items"]!!.jsonArray.first().jsonObject["key"]!!.jsonPrimitive.content)
    }

    @Test
    fun `permissions are checked on every call`() {
        val c = Client("c")
        hub.posted(note("k"))
        val calls = listOf("subscribe" to """{"on":true}""", "list" to "{}", "dismiss" to """{"key":"k"}""", "icons" to """{"packages":["com.a"]}""")
        perms = perms.copy(notificationSharing = false)
        for ((m, p) in calls) {
            val e = error(c, m, p)
            assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
            assertEquals("notifications_not_allowed", reason(e))
        }
        perms = perms.copy(notificationSharing = true, notificationAccess = false)
        for ((m, p) in calls) assertEquals("notification_access", reason(error(c, m, p)))
        assertTrue(port.cancelled.isEmpty())
        call(c, "subscribe", """{"on":false}""")
        assertEquals("no_permission", capabilities(perms, notify = true)["notification.read"])
        assertEquals("unsupported", capabilities(perms)["notification.read"])
        assertEquals("available", capabilities(perms.copy(notificationAccess = true), notify = true)["notification.read"])
    }

    @Test
    fun `dismiss and icons`() {
        val c = Client("c")
        hub.posted(note("k"))
        hub.posted(note("fixed", clearable = false))
        hub.posted(note("secret", pkg = "com.secret", secret = true))
        hub.posted(note("big", pkg = "com.big"))
        call(c, "dismiss", """{"key":"k"}""")
        call(c, "dismiss", """{"key":"yok"}""")
        call(c, "dismiss", """{"key":"secret"}""")
        assertEquals(listOf("k"), port.cancelled)
        assertEquals("not_clearable", reason(error(c, "dismiss", """{"key":"fixed"}""")))
        val icons = call(c, "icons", """{"packages":["com.a","com.secret","com.big","com.yok"]}""")["icons"]!!.jsonObject
        assertEquals(JsonPrimitive("AQI="), icons["com.a"])
        for (p in listOf("com.secret", "com.big", "com.yok")) assertEquals(JsonNull, icons[p])
        for (bad in listOf("{}", """{"packages":[]}""", """{"packages":[1]}""", """{"packages":[${List(25) { "\"p$it\"" }.joinToString(",")}]}""")) {
            assertEquals(ErrorCodes.INVALID_PARAMS, error(c, "icons", bad).code)
        }
        assertEquals(ErrorCodes.INVALID_PARAMS, error(c, "subscribe").code)
    }

    @Test
    fun `clip keeps characters whole and content is not printed`() {
        assertEquals("abc", clip("abc", 3))
        assertEquals("a…", clip("abcde", 4))
        assertEquals("ş".repeat(3), clip("ş".repeat(3), 6))
        assertEquals("🙂🙂…", clip("🙂🙂🙂", 11))
        assertTrue(clip("🙂".repeat(5000), 4096).toByteArray().size <= 4096)
        val n = note("k")
        assertFalse("gizli" in n.toString() || "gizli" in n.toItem().toString())
    }
}
