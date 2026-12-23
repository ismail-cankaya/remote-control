package io.rcontrol.agent.camera

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.protocol.Message
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.screen.DisplaySize
import io.rcontrol.agent.screen.Ice
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.util.concurrent.CopyOnWriteArrayList

private class FakeCamera : CameraPort {
    var available = setOf(Facing.FRONT, Facing.BACK)
    val opened = mutableListOf<CameraConfig>()
    var gate: CompletableDeferred<Unit>? = null

    /** Açılış iptale uymaz (donanım işi yarıda kesilemez). */
    var stubborn = false
    var configureGate: CompletableDeferred<Unit>? = null
    var failOpen: Exception? = null
    var failConfigure: CameraException? = null
    var listener: CameraListener? = null
    var closed = 0
    var answered: String? = null

    override fun facings() = available

    override suspend fun open(c: CameraConfig, l: CameraListener): CameraMedia {
        opened += c
        listener = l
        if (stubborn) withContext(NonCancellable) { gate?.await() } else gate?.await()
        failOpen?.let { throw it }
        return object : CameraMedia {
            override val offerSdp = "v=0 kamera"
            override val encoder = "h264_hw"
            override var size: DisplaySize = c.resolution.size
            override suspend fun answer(sdp: String) {
                require(sdp != "bozuk")
                answered = sdp
            }

            override suspend fun configure(c: CameraConfig) {
                configureGate?.await()
                failConfigure?.let { throw it }
                size = c.resolution.size
            }

            override fun close() {
                closed++
            }
        }
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class CameraManagerTest {
    private val port = FakeCamera()

    private class Pc(id: String = "pc-1") {
        val sent = CopyOnWriteArrayList<Message>()
        val ctx = ConnectionContext({ sent += it }, {}).apply { markPaired(id) }
        fun events(name: String) = sent.filterIsInstance<Event>().filter { it.event == name }
        fun stopped() = events("camera.stopped").map { it.data!!["reason"]!!.jsonPrimitive.content }
    }

    private fun TestScope.manager() = CameraManager(port, backgroundScope)
    private fun reason(e: RpcException) = (e.data as JsonObject)["reason"]!!.jsonPrimitive.content
    private fun JsonObject.text(k: String) = getValue(k).jsonPrimitive.content
    private val CameraManager.phase get() = status.value.phase

    @Test
    fun offByDefaultAndPcCannotStart() = runTest {
        val m = manager()
        val pc = Pc()
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals("no_permission", m.capability(pc.ctx))
        val e = assertThrows<RpcException> { m.start(pc.ctx) }
        assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
        assertEquals("camera_not_started", reason(e))
        assertTrue(port.opened.isEmpty(), "kamera donanımı açılmaz")
    }

    @Test
    fun onlyTheChosenPcSeesIt() = runTest {
        val m = manager()
        val pc = Pc()
        val other = Pc("pc-2")
        m.enable("pc-1", CameraConfig())
        assertEquals("available", m.capability(pc.ctx))
        assertEquals("no_permission", m.capability(other.ctx))
        assertTrue(port.opened.isEmpty(), "PC bağlanmadan donanım açılmaz")
        assertEquals("camera_not_started", reason(assertThrows<RpcException> { m.start(other.ctx) }))
        val r = m.start(pc.ctx)
        assertEquals("v=0 kamera", r.text("sdp"))
        assertEquals(listOf("1280", "720", "30", "front", "720p", "0"), listOf("width", "height", "fps", "facing", "resolution", "rotation").map { r.text(it) })
        assertEquals(CameraPhase.STREAMING, m.phase)
        // Aynı PC'nin ikinci bağlantısı süren yayını almaz.
        assertEquals("busy", reason(assertThrows<RpcException> { m.start(Pc().ctx) }))
    }

    @Test
    fun answerAndIceRules() = runTest {
        val m = manager()
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { m.answer(pc.ctx, "bozuk") }.code)
        m.answer(pc.ctx, "cevap")
        assertEquals("cevap", port.answered)
        port.listener!!.onIce(Ice.CONNECTED)
        advanceTimeBy(20_000)
        assertEquals(CameraPhase.STREAMING, m.phase)
        port.listener!!.onIce(Ice.DISCONNECTED)
        advanceTimeBy(9_000)
        port.listener!!.onIce(Ice.CONNECTED)
        advanceTimeBy(20_000)
        assertEquals(CameraPhase.STREAMING, m.phase, "kısa kopma yayını bitirmez")
        port.listener!!.onIce(Ice.DISCONNECTED)
        advanceTimeBy(10_001)
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals(listOf("ice"), pc.stopped())
        assertEquals(1, port.closed)
    }

    @Test
    fun noAnswerEnds() = runTest {
        val m = manager()
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        advanceTimeBy(15_001)
        assertEquals(listOf("error"), pc.stopped())
        assertEquals(CameraPhase.OFF, m.phase)
    }

    @Test
    fun everyEndClosesTheCameraForGood() = runTest {
        val m = manager()
        val pc = Pc()
        // PC durdurur.
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        m.stop(pc.ctx)
        assertEquals("client", m.status.value.ended)
        assertEquals("camera_not_started", reason(assertThrows<RpcException> { m.start(pc.ctx) }))
        assertTrue(pc.stopped().isEmpty(), "durduran PC'ye olay gitmez")
        // Telefon durdurur.
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        m.disable()
        assertEquals(listOf("phone"), pc.stopped())
        // Kamerayı başka uygulama alır.
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        port.listener!!.onCameraLost()
        runCurrent()
        assertEquals(listOf("phone", "camera_lost"), pc.stopped())
        // Eşleşme kaldırılır.
        m.enable("pc-1", CameraConfig())
        m.clientRevoked("pc-9")
        assertEquals(CameraPhase.READY, m.phase)
        m.clientRevoked("pc-1")
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals(3, port.closed)
    }

    @Test
    fun connectionLossEnds() = runTest {
        val m = manager()
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        pc.ctx.fireClosed()
        runCurrent()
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals("connection", m.status.value.ended)
        assertTrue(pc.stopped().isEmpty())
    }

    @Test
    fun unusedCameraTurnsItselfOff() = runTest {
        val m = manager()
        m.enable("pc-1", CameraConfig())
        advanceTimeBy(5 * 60_000 + 1)
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals("timeout", m.status.value.ended)
        // Yayın başladıysa süre işlemez.
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        port.listener!!.onIce(Ice.CONNECTED)
        advanceTimeBy(60 * 60_000)
        assertEquals(CameraPhase.STREAMING, m.phase)
    }

    @Test
    fun stopWhileOpeningClosesHardware() = runTest {
        val m = manager()
        val pc = Pc()
        port.gate = CompletableDeferred()
        m.enable("pc-1", CameraConfig())
        val r = async { runCatching { m.start(pc.ctx) } }
        runCurrent()
        m.disable() // açılışın bitmesini beklemez, keser
        assertEquals("not_streaming", reason(r.await().exceptionOrNull() as RpcException))
        assertEquals(0, port.closed)
        assertEquals(CameraPhase.OFF, m.phase)
        // Kesilemeyen açılış bitince kamera kapatılır.
        port.stubborn = true
        port.gate = CompletableDeferred()
        m.enable("pc-1", CameraConfig())
        val r2 = async { runCatching { m.start(pc.ctx) } }
        runCurrent()
        val off = launch { m.disable() }
        runCurrent()
        assertEquals(CameraPhase.OFF, m.phase)
        port.gate!!.complete(Unit)
        off.join()
        assertEquals("not_streaming", reason(r2.await().exceptionOrNull() as RpcException))
        assertEquals(1, port.closed)
    }

    @Test
    fun cancelledStartClosesHardware() = runTest {
        val m = manager()
        val pc = Pc()
        port.stubborn = true
        port.gate = CompletableDeferred()
        m.enable("pc-1", CameraConfig())
        val r = launch { m.start(pc.ctx) }
        runCurrent()
        r.cancel() // bağlantı koptu: sunucu isteği iptal eder
        port.gate!!.complete(Unit)
        r.join()
        assertEquals(1, port.closed)
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals("connection", m.status.value.ended)
    }

    @Test
    fun stopDuringConfigureWins() = runTest {
        val m = manager()
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        m.start(pc.ctx)
        port.configureGate = CompletableDeferred()
        val r = async { runCatching { m.configure(pc.ctx, Facing.BACK, null, null) } }
        runCurrent()
        m.stop(pc.ctx)
        assertEquals(1, port.closed)
        port.failConfigure = CameraException("camera_failed", "Kamera kapandı")
        port.configureGate!!.complete(Unit)
        assertEquals("not_streaming", reason(r.await().exceptionOrNull() as RpcException))
        assertEquals(CameraPhase.OFF, m.phase)
        assertEquals(Facing.FRONT, m.status.value.config.facing)
    }

    @Test
    fun openFailuresReportWhy() = runTest {
        val m = manager()
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        port.failOpen = CameraException("camera_in_use", "Kamera başka bir uygulamada")
        val busy = assertThrows<RpcException> { m.start(pc.ctx) }
        assertEquals(ErrorCodes.UNAVAILABLE to "camera_in_use", busy.code to reason(busy))
        assertEquals(CameraPhase.OFF, m.phase)
        m.enable("pc-1", CameraConfig())
        port.failOpen = CameraException("camera_permission", "İzin yok")
        assertEquals(ErrorCodes.PERMISSION_DENIED, assertThrows<RpcException> { m.start(pc.ctx) }.code)
        m.enable("pc-1", CameraConfig())
        port.failOpen = IllegalStateException("x")
        assertEquals(ErrorCodes.INTERNAL, assertThrows<RpcException> { m.start(pc.ctx) }.code)
        assertEquals(CameraPhase.OFF, m.phase)
    }

    @Test
    fun configureFromBothSides() = runTest {
        val m = manager()
        val pc = Pc()
        m.enable("pc-1", CameraConfig())
        assertEquals("not_streaming", reason(assertThrows<RpcException> { m.configure(pc.ctx, Facing.BACK, null, null) }))
        m.configure(Facing.BACK) // beklerken telefondan
        val r = m.start(pc.ctx)
        assertEquals("back", r.text("facing"))
        assertTrue(pc.events("camera.changed").isEmpty())
        val c = m.configure(pc.ctx, null, CameraResolution.FULL_HD, 90)
        assertEquals(listOf("1920", "1080p", "90", "back"), listOf("width", "resolution", "rotation", "facing").map { c.text(it) })
        assertEquals(CameraConfig(Facing.BACK, CameraResolution.FULL_HD, 90), m.status.value.config)
        m.configure(Facing.FRONT) // yalnız verilen alan değişir
        assertEquals(CameraConfig(Facing.FRONT, CameraResolution.FULL_HD, 90), m.status.value.config)
        assertEquals("front", pc.events("camera.changed").single().data!!.text("facing"))
        // Başarısız geçiş ayarı değiştirmez, yayını bitirmez.
        port.failConfigure = CameraException("camera_failed", "olmadı")
        assertEquals("camera_failed", reason(assertThrows<RpcException> { m.configure(pc.ctx, Facing.BACK, null, null) }))
        assertEquals(Facing.FRONT, m.status.value.config.facing)
        assertEquals(CameraPhase.STREAMING, m.phase)
    }

    @Test
    fun routerRules() = runTest {
        val next = Router { _, req -> JsonPrimitive("next:${req.method}") }
        val pc = Pc()
        fun req(method: String, params: String = "{}") = Request(1, method, Json.parseToJsonElement(params).jsonObject)
        assertEquals("unsupported", reason(assertThrows<RpcException> { CameraRouter(null, next).handle(pc.ctx, req("camera.start")) }))
        assertEquals(JsonPrimitive("next:fs.list"), CameraRouter(null, next).handle(pc.ctx, req("fs.list")))
        val m = manager()
        val r = CameraRouter(m, next)
        for (bad in listOf("""{"facing":"side"}""", """{"resolution":"4k"}""", """{"rotation":45}""", """{"rotation":4294967296}""")) {
            assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { r.handle(pc.ctx, req("camera.configure", bad)) }.code, bad)
        }
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { r.handle(pc.ctx, req("camera.answer")) }.code)
        assertEquals(ErrorCodes.UNKNOWN_METHOD, assertThrows<RpcException> { r.handle(pc.ctx, req("camera.record")) }.code)
        port.available = emptySet()
        assertEquals("unsupported", m.capability(pc.ctx))
        assertEquals("unsupported", reason(assertThrows<RpcException> { r.handle(pc.ctx, req("camera.start")) }))
        assertFalse(port.opened.isNotEmpty())
    }
}
