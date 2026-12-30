package io.rcontrol.agent.device

import io.rcontrol.agent.identity.Identity
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.protocol.Message
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.yield
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class FakePlatform : Platform {
    var perms = Permissions(accessibility = true, allFiles = true, notificationPolicy = true, batteryOptimization = true, notifications = true)
    val actions = mutableListOf<GlobalAction>()
    val keys = mutableListOf<MediaKey>()
    val volumes = mutableMapOf(Stream.MEDIA to 40, Stream.RING to 80, Stream.NOTIFICATION to 80, Stream.ALARM to 100, Stream.CALL to 60)
    var ringer = RingerMode.NORMAL
    var failAction: Exception? = null
    override val permissionChanges = MutableSharedFlow<Unit>(extraBufferCapacity = 8)
    override val identity get() = Identity("dev-1", "Telefonum", appVersion = "0.4.0")
    override val osVersion = "Android 15 (API 35)"
    override fun permissions() = perms
    override fun systemInfo() = JsonObject(mapOf("hostname" to JsonPrimitive("Pixel"), "cpu" to JsonObject(mapOf("percent" to kotlinx.serialization.json.JsonNull))))
    override fun globalAction(a: GlobalAction) {
        failAction?.let { throw it }
        actions += a
    }
    override fun audioStreams() = Stream.entries.map { StreamVolume(it, volumes.getValue(it)) }
    override fun setStream(s: Stream, v: Int) {
        volumes[s] = v / 10 * 10 // gerçek cihaz adıma yuvarlar
    }
    override fun ringerMode() = ringer
    override fun setRingerMode(m: RingerMode) {
        ringer = m
    }
    override fun mediaKey(k: MediaKey) {
        keys += k
    }
    override var ringing = false
    override fun ring(on: Boolean, by: String) {
        failAction?.let { throw it }
        ringing = on
    }
    val images = mutableListOf<ByteArray>()
    override fun setClipboardImage(image: ByteArray, by: String) {
        failAction?.let { throw it }
        images += image
    }
    val clips = mutableListOf<Pair<String, Boolean>>()
    override fun setClipboard(text: String, sensitive: Boolean, by: String) {
        failAction?.let { throw it }
        clips += text to sensitive
    }
}

class DeviceRouterTest {
    private val p = FakePlatform()
    private val router = DeviceRouter(p, screen = true)
    private val sent = mutableListOf<Message>()
    private val conn = ConnectionContext({ sent += it }, {}).apply { markPaired("c-1") }

    private fun call(method: String, params: String = "{}"): JsonElement = runBlocking {
        router.handle(conn, Request(1, method, Json.parseToJsonElement(params).jsonObject))
    }

    private fun error(method: String, params: String = "{}"): RpcException =
        runCatching { call(method, params) }.exceptionOrNull() as? RpcException ?: error("hata beklenirdi: $method")

    @Test
    fun `screen caps unsupported without screen port`() {
        p.perms = Permissions(true, true, true, batteryOptimization = false, notifications = true)
        val caps = capabilities(p.perms, screen = false)
        assertEquals("unsupported", caps["screen.view"])
        assertEquals("unsupported", caps["screen.control"])
    }

    @Test
    fun `clipboard set writes text and keeps sensitive flag`() {
        call("clipboard.set", """{"text":"Çağrı\n🙂"}""")
        call("clipboard.set", """{"text":"p","sensitive":true}""")
        assertEquals(listOf("Çağrı\n🙂" to false, "p" to true), p.clips)
        val max = "ş".repeat(64 shl 10)
        call("clipboard.set", """{"text":"$max"}""")
        for (bad in listOf("{}", """{"text":""}""", """{"text":3}""", """{"text":"a\u0000"}""", """{"text":"${max}a"}""", """{"text":"a","sensitive":1}""")) {
            assertEquals("invalid_params", error("clipboard.set", bad).code)
        }
        assertEquals(3, p.clips.size)
        p.failAction = IllegalStateException("gizli")
        val e = error("clipboard.set", """{"text":"gizli"}""")
        assertEquals("unavailable", e.code)
        assertFalse("gizli" in e.message.orEmpty())
    }

    @Test
    fun `ring needs its own switch`() {
        assertEquals("find_not_allowed", error("android.ring", """{"on":true}""").data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        assertFalse(p.ringing)
        p.perms = p.perms.copy(find = true)
        assertEquals("available", capabilities(p.perms)["android.ring"])
        fun ringing(params: String) = call("android.ring", params).jsonObject["ringing"]!!.jsonPrimitive.content
        assertEquals("true", ringing("""{"on":true}"""))
        assertEquals("true", ringing("{}"))
        assertEquals("false", ringing("""{"on":false}"""))
        p.failAction = IllegalStateException("x")
        assertEquals("unavailable", error("android.ring", """{"on":true}""").code)
    }

    @Test
    fun `clipboard image comes in ordered pieces`() {
        fun b64(s: String) = java.util.Base64.getEncoder().encodeToString(s.toByteArray())
        fun part(offset: Int, data: String, id: String = "a", size: Int = 6) =
            """{"id":"$id","offset":$offset,"size":$size,"data":"${b64(data)}"}"""
        call("clipboard.setImage", part(0, "abc"))
        assertTrue(p.images.isEmpty())
        call("clipboard.setImage", part(3, "def"))
        assertEquals("abcdef", String(p.images.single()))
        call("clipboard.setImage", part(0, "abc"))
        for (bad in listOf(part(2, "x"), part(3, "defg"), part(3, "d", id = "b"), part(0, "a", size = 17 shl 20), """{"id":"a"}""")) {
            assertEquals("invalid_params", error("clipboard.setImage", bad).code, bad)
        }
        p.perms = p.perms.copy(clipboard = false)
        assertEquals("permission_denied", error("clipboard.setImage", part(3, "def")).code)
        assertEquals(1, p.images.size)
    }

    @Test
    fun `clipboard get unsupported and switch off denies set`() {
        val e = error("clipboard.get")
        assertEquals("unavailable", e.code)
        assertEquals("unsupported", e.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        p.perms = p.perms.copy(clipboard = false)
        assertEquals("no_permission", capabilities(p.perms)["clipboard.write"])
        assertEquals("unsupported", capabilities(p.perms)["clipboard.read"])
        val d = error("clipboard.set", """{"text":"a"}""")
        assertEquals("permission_denied", d.code)
        assertEquals("clipboard_not_allowed", d.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        assertTrue(p.clips.isEmpty())
    }

    @Test
    fun `capabilities follow permissions`() {
        for (acc in listOf(true, false)) for (files in listOf(true, false)) for (dnd in listOf(true, false)) {
            p.perms = Permissions(acc, files, dnd, batteryOptimization = false, notifications = true)
            val r = call("device.capabilities").jsonObject
            val caps = r["capabilities"]!!.jsonObject.mapValues { it.value.jsonPrimitive.content }
            val a = if (acc) "available" else "no_permission"
            val f = if (files) "available" else "no_permission"
            assertEquals(
                mapOf(
                    "power.lock" to a, "android.globalAction" to a,
                    "system.info" to "available", "netguard" to "unsupported", "alerts.watch" to "available", "lock.settings" to "available", "balance.phone" to "unsupported", "notification.read" to "unsupported", "call.incoming" to "unsupported",
                    "audio.volume" to "available", "audio.media" to "available",
                    "audio.streams" to "available", "audio.ringer" to "available",
                    "fs.read" to f, "fs.write" to f, "fs.recycle" to "unsupported",
                    "power.shutdown" to "unsupported", "power.restart" to "unsupported",
                    "power.sleep" to "unsupported", "power.hibernate" to "unsupported",
                    "power.logoff" to "unsupported",
                    "process.list" to "unsupported", "process.kill" to "unsupported",
                    "clipboard.read" to "unsupported", "clipboard.write" to "available", "clipboard.imageWrite" to "available", "android.ring" to "no_permission",
                    "screen.view" to "available", "screen.control" to a, "screen.record" to "available",
                    "camera.stream" to "unsupported",
                ),
                caps,
            )
            val session = r["session"]!!.jsonObject
            assertTrue(session["active"]!!.jsonPrimitive.boolean)
            assertEquals(kotlinx.serialization.json.JsonNull, session["user"])
            val perms = r["permissions"]!!.jsonObject.mapValues { it.value.jsonPrimitive.content }
            fun g(b: Boolean) = if (b) "granted" else "denied"
            assertEquals(
                mapOf("accessibility" to g(acc), "allFiles" to g(files), "notificationPolicy" to g(dnd),
                    "batteryOptimization" to "denied", "notifications" to "granted"),
                perms,
            )
        }
    }

    @Test
    fun `globalAction without accessibility → permission_denied reason accessibility`() {
        p.perms = p.perms.copy(accessibility = false)
        for ((m, params) in listOf("android.globalAction" to """{"action":"home"}""", "power.lock" to "{}")) {
            val e = error(m, params)
            assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
            assertEquals("accessibility", e.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        }
        assertTrue(p.actions.isEmpty())
    }

    @Test
    fun `permission revoked while running → permission_denied, not a crash`() {
        p.failAction = PermissionDeniedException("accessibility")
        val e = error("android.globalAction", """{"action":"back"}""")
        assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
        assertEquals("accessibility", e.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
    }

    @Test
    fun `global actions map protocol names`() {
        val names = listOf("back", "home", "recents", "notifications", "quickSettings", "powerDialog", "lockScreen")
        names.forEach { call("android.globalAction", """{"action":"$it"}""") }
        call("power.lock")
        assertEquals(GlobalAction.entries + GlobalAction.LOCK_SCREEN, p.actions)
        assertEquals(names, GlobalAction.entries.map { it.wire })
    }

    @Test
    fun `silent without notification policy → permission_denied`() {
        p.perms = p.perms.copy(notificationPolicy = false)
        val e = error("audio.setRingerMode", """{"mode":"silent"}""")
        assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
        assertEquals("notification_policy", e.data!!.jsonObject["reason"]!!.jsonPrimitive.content)
        // Titreşim izin istemez.
        assertEquals("vibrate", call("audio.setRingerMode", """{"mode":"vibrate"}""").jsonObject["mode"]!!.jsonPrimitive.content)
        assertEquals("vibrate", call("audio.ringerMode").jsonObject["mode"]!!.jsonPrimitive.content)
    }

    @Test
    fun `unknown action → invalid_params`() {
        assertEquals(ErrorCodes.INVALID_PARAMS, error("android.globalAction", """{"action":"reboot"}""").code)
        assertEquals(ErrorCodes.INVALID_PARAMS, error("android.globalAction").code)
        assertEquals(ErrorCodes.INVALID_PARAMS, error("audio.setRingerMode", """{"mode":"loud"}""").code)
        assertEquals(ErrorCodes.INVALID_PARAMS, error("audio.setStream", """{"stream":"music","volume":5}""").code)
        assertEquals(ErrorCodes.INVALID_PARAMS, error("audio.mediaKey", """{"key":"rewind"}""").code)
    }

    @Test
    fun `volume out of 0__100 → invalid_params`() {
        for (v in listOf("-1", "101", "\"50\"", "50.5")) {
            assertEquals(ErrorCodes.INVALID_PARAMS, error("audio.set", """{"volume":$v}""").code, v)
            assertEquals(ErrorCodes.INVALID_PARAMS, error("audio.setStream", """{"stream":"ring","volume":$v}""").code, v)
        }
    }

    @Test
    fun `audio get set mute work on media stream`() {
        assertEquals(40, call("audio.get").jsonObject["volume"]!!.jsonPrimitive.int)
        val r = call("audio.set", """{"volume":57}""").jsonObject
        assertEquals(50, r["volume"]!!.jsonPrimitive.int) // gerçek değer döner
        assertFalse(r["muted"]!!.jsonPrimitive.boolean)
        val m = call("audio.mute", """{"muted":true}""").jsonObject
        assertEquals(0, m["volume"]!!.jsonPrimitive.int)
        assertTrue(m["muted"]!!.jsonPrimitive.boolean)
        val u = call("audio.mute", """{"muted":false}""").jsonObject
        assertEquals(50, u["volume"]!!.jsonPrimitive.int)
        call("audio.mediaKey", """{"key":"playPause"}""")
        assertEquals(listOf(MediaKey.PLAY_PAUSE), p.keys)
    }

    @Test
    fun `streams list and set returns actual`() {
        val s = call("audio.streams").jsonObject["streams"]!!.jsonArray
        assertEquals(listOf("media", "ring", "notification", "alarm", "call"), s.map { it.jsonObject["stream"]!!.jsonPrimitive.content })
        val r = call("audio.setStream", """{"stream":"alarm","volume":33}""").jsonObject
        assertEquals("alarm", r["stream"]!!.jsonPrimitive.content)
        assertEquals(30, r["volume"]!!.jsonPrimitive.int)
    }

    @Test
    fun `power_shutdown → unavailable`() {
        for (m in listOf("power.shutdown", "power.restart", "power.sleep", "power.hibernate", "power.logoff", "power.cancel", "power.state", "process.list", "process.kill")) {
            assertEquals(ErrorCodes.UNAVAILABLE, error(m).code, m)
        }
        assertEquals(ErrorCodes.UNKNOWN_METHOD, error("foo.bar").code)
    }

    @Test
    fun `system info passes platform object through`() {
        assertEquals(p.systemInfo(), call("system.info"))
    }

    @Test
    fun `device info`() {
        val r = call("device.info").jsonObject
        assertEquals("dev-1", r["deviceId"]!!.jsonPrimitive.content)
        assertEquals("android", r["platform"]!!.jsonPrimitive.content)
        assertEquals("Android 15 (API 35)", r["osVersion"]!!.jsonPrimitive.content)
        assertEquals("0.4.0", r["appVersion"]!!.jsonPrimitive.content)
    }

    @Test
    fun `permission change emits capabilitiesChanged to paired connections only`() = runTest {
        val pairedSent = mutableListOf<Message>()
        val unpairedSent = mutableListOf<Message>()
        val paired = ConnectionContext({ pairedSent += it }, {}).apply { markPaired("c-1") }
        val unpaired = ConnectionContext({ unpairedSent += it }, {})
        val job = launch { router.broadcastCapabilityChanges { listOf(paired, unpaired) } }
        yield()
        p.perms = p.perms.copy(accessibility = false)
        p.permissionChanges.emit(Unit)
        yield()
        val e = pairedSent.single() as Event
        assertEquals("device.capabilitiesChanged", e.event)
        assertEquals("no_permission", e.data!!["capabilities"]!!.jsonObject["power.lock"]!!.jsonPrimitive.content)
        assertTrue(unpairedSent.isEmpty())
        job.cancel()
    }

    @Test
    fun `camera start and stop emit capabilitiesChanged per connection`() = runTest {
        val port = object : io.rcontrol.agent.camera.CameraPort {
            override fun facings() = setOf(io.rcontrol.agent.camera.Facing.BACK)
            override suspend fun open(c: io.rcontrol.agent.camera.CameraConfig, l: io.rcontrol.agent.camera.CameraListener) =
                throw IllegalStateException("PC bağlanmadan açılmaz")
        }
        val camera = io.rcontrol.agent.camera.CameraManager(port, backgroundScope)
        val r = DeviceRouter(p, camera = camera)
        val sent = mutableListOf<Message>()
        val otherSent = mutableListOf<Message>()
        val btSent = mutableListOf<Message>()
        val chosen = ConnectionContext({ sent += it }, {}).apply { markPaired("c-1") }
        val other = ConnectionContext({ otherSent += it }, {}).apply { markPaired("c-2") }
        val bt = ConnectionContext({ btSent += it }, {}, bluetooth = true).apply { markPaired("c-1") }
        val job = launch { r.broadcastCapabilityChanges { listOf(chosen, other, bt) } }
        testScheduler.runCurrent()
        fun states(l: List<Message>) = l.map {
            (it as Event).data!!["capabilities"]!!.jsonObject["camera.stream"]!!.jsonPrimitive.content
        }
        camera.enable("c-1", io.rcontrol.agent.camera.CameraConfig())
        testScheduler.runCurrent()
        camera.configure(rotation = 90) // yetenek değişmez
        testScheduler.runCurrent()
        camera.disable()
        testScheduler.runCurrent()
        assertEquals(listOf("available", "no_permission"), states(sent))
        assertEquals(listOf("no_permission", "no_permission"), states(otherSent))
        assertEquals(listOf("transport_unsupported", "transport_unsupported"), states(btSent))
        job.cancel()
    }
}
