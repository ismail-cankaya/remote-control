package io.rcontrol.agent.screen

import io.rcontrol.agent.device.GlobalAction
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.protocol.Message
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.int
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.util.concurrent.CopyOnWriteArrayList

class FakeSession(override var size: DisplaySize, private val log: MutableList<String>) : MediaSession {
    override val offerSdp = "v=0 fake"
    override val encoder = "h264_hw"
    var closed = false
    var answered: String? = null

    override suspend fun answer(sdp: String) {
        require(sdp != "bozuk") { "bozuk SDP" }
        answered = sdp
    }

    override fun setQuality(q: Quality, size: DisplaySize): DisplaySize {
        log += "setQuality:${q.wire}:${size.width}x${size.height}"
        this.size = size
        return size
    }

    var recordFails: String? = null
    override fun record(on: Boolean): String? {
        log += "record:$on"
        return recordFails
    }

    override fun close() {
        closed = true
        log += "close"
    }
}

class FakePort : ScreenPort {
    var display = DisplaySize(1080, 2400)
    val calls = CopyOnWriteArrayList<String>()
    val displayFlow = MutableSharedFlow<DisplaySize>(extraBufferCapacity = 8)
    val revokedFlow = MutableSharedFlow<Unit>(extraBufferCapacity = 8)
    var projection = false
    var consent = CompletableDeferred<Consent>()
    var session: FakeSession? = null
    var listener: StreamListener? = null
    var onOpen: (() -> Unit)? = null

    override fun displaySize() = display
    override val displayChanges get() = displayFlow
    override val projectionRevoked get() = revokedFlow
    override fun hasProjection() = projection

    var consentViewer: String? = null

    override suspend fun requestConsent(auto: Boolean, viewer: String): Consent {
        consentViewer = viewer
        calls += "consent:$auto"
        val r = try {
            consent.await()
        } catch (e: kotlinx.coroutines.CancellationException) {
            calls += "consentCancelled"
            throw e
        }
        if (r == Consent.GRANTED) projection = true
        return r
    }

    override suspend fun open(q: Quality, size: DisplaySize, viewer: String, l: StreamListener): MediaSession {
        calls += "open:${q.wire}:${size.width}x${size.height}:$viewer"
        listener = l
        onOpen?.invoke()
        return FakeSession(size, calls).also { session = it }
    }

    override fun stopProjection() {
        calls += "stopProjection"
        projection = false
    }

    override fun setAwake(on: Boolean) {
        calls += "awake:$on"
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class ScreenManagerTest {
    private val port = FakePort()
    private val gestures = CopyOnWriteArrayList<Gesture>()
    private var keep = false
    private var auto = true
    private val settings = object : ScreenSettings {
        override fun keepSharing() = keep
        override fun autoConsent() = auto
    }

    private class Owner {
        val sent = CopyOnWriteArrayList<Message>()
        val ctx = ConnectionContext({ sent += it }, {}).apply { markPaired("c-1") }
        fun events() = sent.filterIsInstance<Event>()
        fun event(name: String) = events().last { it.event == name }
    }

    private fun TestScope.manager() = ScreenManager(
        port, { gestures += it; true }, settings, backgroundScope, { testScheduler.currentTime },
        viewerName = { "Masaüstü" },
    )

    /** Onayla başlatır ve teklif sonucunu döner. */
    private suspend fun TestScope.started(m: ScreenManager, o: Owner, q: Quality = Quality.MEDIUM): JsonObject {
        val r = async { m.start(o.ctx, q) }
        runCurrent()
        if (!port.projection) port.consent.complete(Consent.GRANTED)
        return r.await()
    }

    private fun reason(e: RpcException) = (e.data as JsonObject)["reason"]!!.jsonPrimitive.content

    @Test
    fun targetSizeTable() {
        val p = DisplaySize(1080, 2400)
        assertEquals(DisplaySize(576, 1280), targetSize(p, Quality.LOW))
        assertEquals(DisplaySize(864, 1920), targetSize(p, Quality.MEDIUM))
        assertEquals(DisplaySize(1080, 2400), targetSize(p, Quality.HIGH))
        assertEquals(DisplaySize(720, 1280), targetSize(DisplaySize(720, 1280), Quality.MEDIUM))
        assertEquals(DisplaySize(1920, 864), targetSize(DisplaySize(2400, 1080), Quality.MEDIUM))
        assertEquals(listOf(2_000_000, 4_000_000, 8_000_000), Quality.entries.map(::bitrate))
    }

    /** Otomatik onay açık olsa da misafire telefonun sahibi onay verir; misafirin dokunuşu işlenmez. */
    @Test
    fun guestAsksOwnerAndCannotTouch() = runTest {
        val m = manager()
        val o = Owner().apply { ctx.markPaired("c-1", java.time.Instant.MAX) }
        started(m, o)
        assertEquals("false", (o.event("screen.consentPending").data as JsonObject)["auto"]!!.jsonPrimitive.content)
        port.listener!!.onInput("""{"t":"move","x":0.5,"y":0.5}""")
        port.listener!!.onInput("""{"t":"button","b":"left","down":true}""")
        port.listener!!.onInput("""{"t":"button","b":"left","down":false}""")
        runCurrent()
        assertTrue(gestures.isEmpty())
        m.expire(o.ctx)
        assertEquals("guest_expired", (o.event("screen.stopped").data as JsonObject)["reason"]!!.jsonPrimitive.content)
    }

    @Test
    fun startAsksConsentAndSendsPending() = runTest {
        val m = manager()
        val o = Owner()
        val r = async { m.start(o.ctx, Quality.MEDIUM) }
        runCurrent()
        assertEquals(listOf("awake:true", "consent:true"), port.calls.toList())
        assertEquals("true", o.event("screen.consentPending").data!!["auto"]!!.jsonPrimitive.content)
        assertEquals("Masaüstü", port.consentViewer, "otomatik onay günlüğü için kumanda adı")
        port.consent.complete(Consent.GRANTED)
        val res = r.await()
        assertEquals("open:medium:864x1920:Masaüstü", port.calls.last())
        assertEquals("v=0 fake", res["sdp"]!!.jsonPrimitive.content)
        assertEquals("h264_hw", res["encoder"]!!.jsonPrimitive.content)
        assertEquals(listOf(864, 1920, 30), listOf("width", "height", "fps").map { res[it]!!.jsonPrimitive.int })
    }

    @Test
    fun recordOnlyByOwnerWithReason() = runTest {
        port.projection = true
        val m = manager()
        val o = Owner()
        assertEquals("not_streaming", reason(assertThrows<RpcException> { m.record(o.ctx, true) }))
        started(m, o)
        assertEquals("not_streaming", reason(assertThrows<RpcException> { m.record(Owner().ctx, true) }))
        m.record(o.ctx, true)
        m.record(o.ctx, false)
        assertEquals(listOf("record:true", "record:false"), port.calls.takeLast(2))
        port.session!!.recordFails = "no_indicator"
        assertEquals("no_indicator", reason(assertThrows<RpcException> { m.record(o.ctx, true) }))
    }

    @Test
    fun keepSharingSkipsConsent() = runTest {
        port.projection = true
        val m = manager()
        val o = Owner()
        started(m, o)
        assertFalse(port.calls.any { it.startsWith("consent") })
        assertTrue(o.events().none { it.event == "screen.consentPending" })
    }

    @Test
    fun consentDeniedAndTimeout() = runTest {
        val m = manager()
        val o = Owner()
        val r = async { runCatching { m.start(o.ctx, Quality.LOW) } }
        runCurrent()
        port.consent.complete(Consent.DENIED)
        val e = r.await().exceptionOrNull() as RpcException
        assertEquals(ErrorCodes.PERMISSION_DENIED, e.code)
        assertEquals("consent_denied", reason(e))
        assertEquals("awake:false", port.calls.last())

        port.consent = CompletableDeferred()
        val r2 = async { runCatching { m.start(o.ctx, Quality.LOW) } }
        runCurrent()
        advanceTimeBy(60_001)
        val e2 = r2.await().exceptionOrNull() as RpcException
        assertEquals("consent_timeout", reason(e2))
        runCurrent()
        assertTrue("consentCancelled" in port.calls, "süresi dolan bekleme iptal edilir")
        assertEquals("awake:false", port.calls.filter { it.startsWith("awake") }.last())
    }

    @Test
    fun secondStartIsBusy() = runTest {
        val m = manager()
        val a = Owner()
        val b = Owner()
        val r = async { m.start(a.ctx, Quality.LOW) }
        runCurrent()
        val e = assertThrows<RpcException> { m.start(b.ctx, Quality.LOW) }
        assertEquals(ErrorCodes.UNAVAILABLE, e.code)
        assertEquals("busy", reason(e))
        port.consent.complete(Consent.GRANTED)
        r.await()
        assertEquals("busy", reason(assertThrows<RpcException> { m.start(b.ctx, Quality.LOW) }))
    }

    @Test
    fun ownerClosedDuringConsent() = runTest {
        val m = manager()
        val o = Owner()
        val r = async { runCatching { m.start(o.ctx, Quality.LOW) } }
        runCurrent()
        o.ctx.fireClosed()
        runCurrent()
        // Onay beklemesi iptal edilir: geç gelen onay projeksiyon almaz.
        assertTrue("consentCancelled" in port.calls)
        assertTrue(r.await().isFailure)
        assertFalse(port.calls.any { it.startsWith("open") })
        assertFalse(port.projection)
        assertEquals("awake:false", port.calls.filter { it.startsWith("awake") }.last())
        port.consent = CompletableDeferred()
        started(m, Owner()) // busy değil
    }

    @Test
    fun answerTimeoutStops() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        advanceTimeBy(15_001)
        assertTrue(port.session!!.closed)
        assertEquals("error", o.event("screen.stopped").data!!["reason"]!!.jsonPrimitive.content)
        assertEquals("awake:false", port.calls.filter { it.startsWith("awake") }.last())
    }

    @Test
    fun answerAndOwnership() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        assertEquals(ErrorCodes.INVALID_PARAMS, assertThrows<RpcException> { m.answer(o.ctx, "bozuk") }.code)
        m.answer(o.ctx, "v=0 cevap")
        assertEquals("v=0 cevap", port.session!!.answered)
        val other = Owner()
        assertEquals("not_streaming", reason(assertThrows<RpcException> { m.answer(other.ctx, "v=0") }))
        assertEquals("not_streaming", reason(assertThrows<RpcException> { m.stop(other.ctx) }))
    }

    @Test
    fun iceDisconnectedGrace() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        port.listener!!.onIce(Ice.CONNECTED)
        port.listener!!.onIce(Ice.DISCONNECTED)
        advanceTimeBy(9_000)
        port.listener!!.onIce(Ice.CONNECTED)
        advanceTimeBy(20_000)
        assertFalse(port.session!!.closed)
        port.listener!!.onIce(Ice.DISCONNECTED)
        advanceTimeBy(10_001)
        assertTrue(port.session!!.closed)
        assertEquals("ice", o.event("screen.stopped").data!!["reason"]!!.jsonPrimitive.content)

        val o2 = Owner()
        started(m, o2)
        port.listener!!.onIce(Ice.FAILED)
        runCurrent()
        assertTrue(port.session!!.closed)
    }

    @Test
    fun stopKeepsProjectionWhenKeepSharing() = runTest {
        keep = true
        val m = manager()
        val o = Owner()
        started(m, o)
        m.stop(o.ctx)
        assertTrue(port.session!!.closed)
        assertFalse("stopProjection" in port.calls)
        assertEquals("client", o.event("screen.stopped").data!!["reason"]!!.jsonPrimitive.content)
        assertEquals("awake:false", port.calls.filter { it.startsWith("awake") }.last())

        keep = false
        started(m, o) // projeksiyon sürüyor: onay yok
        m.stop(o.ctx)
        assertTrue("stopProjection" in port.calls)
    }

    @Test
    fun connectionCloseStopsSilently() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        o.ctx.fireClosed()
        runCurrent()
        assertTrue(port.session!!.closed)
        assertTrue(o.events().none { it.event == "screen.stopped" })
    }

    @Test
    fun projectionRevokedStops() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        port.projection = false
        port.revokedFlow.emit(Unit)
        runCurrent()
        assertTrue(port.session!!.closed)
        assertEquals("projection_revoked", o.event("screen.stopped").data!!["reason"]!!.jsonPrimitive.content)
    }

    @Test
    fun rotationSendsResizedAndCancelsStroke() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        port.listener!!.onInput("""{"t":"move","x":0.5,"y":0.5}""")
        port.listener!!.onInput("""{"t":"button","b":"left","down":true}""")
        port.listener!!.onInput("""{"t":"move","x":0.5,"y":0.7}""")
        runCurrent()
        port.display = DisplaySize(2400, 1080)
        port.displayFlow.emit(port.display)
        runCurrent()
        assertTrue(gestures.last() is Gesture.StrokeEnd, "süren vuruş biter")
        assertEquals("setQuality:medium:1920x864", port.calls.last())
        val e = o.event("screen.resized").data!!
        assertEquals(listOf(1920, 864), listOf(e["width"]!!.jsonPrimitive.int, e["height"]!!.jsonPrimitive.int))
    }

    @Test
    fun displayChangeWithSameSizeIsIgnored() = runTest {
        // Android `onDisplayChanged` boyut değişmeden de gelir (parlaklık, yenileme hızı);
        // ilk gelen değer de aynı boyutsa yakalama yeniden kurulmaz, `screen.resized` gitmez.
        val m = manager()
        val o = Owner()
        started(m, o)
        port.listener!!.onInput("""{"t":"move","x":0.5,"y":0.5}""")
        port.listener!!.onInput("""{"t":"button","b":"left","down":true}""")
        runCurrent()
        val before = gestures.size
        port.displayFlow.emit(port.display)
        runCurrent()
        assertTrue(port.calls.none { it.startsWith("setQuality") }, "yakalama yeniden kurulmadı")
        assertTrue(o.events().none { it.event == "screen.resized" })
        assertEquals(before, gestures.size, "süren vuruş kesilmedi")
        // Gerçek döndürmeden sonra aynı boyutun tekrarı da yok sayılır.
        port.display = DisplaySize(2400, 1080)
        port.displayFlow.emit(port.display)
        port.displayFlow.emit(port.display)
        runCurrent()
        assertEquals(1, o.events().count { it.event == "screen.resized" })
    }

    @Test
    fun endWaitsForGestureInProgressAndStopsInput() {
        // Gerçek iş parçacıkları: giriş döngüsü bir hareketi uygularken yayın biterse
        // `end` vuruşu ancak o hareket bitince kapatır ve sonra gelen giriş uygulanmaz.
        val scope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.Default)
        val entered = java.util.concurrent.CountDownLatch(1)
        val release = java.util.concurrent.CountDownLatch(1)
        val log = CopyOnWriteArrayList<String>()
        val sink = GestureSink { g ->
            if (g is Gesture.StrokeStart) {
                log += "start>"
                entered.countDown()
                release.await(5, java.util.concurrent.TimeUnit.SECONDS)
                log += "<start"
            } else {
                log += g::class.simpleName!!
            }
            true
        }
        port.projection = true
        val m = ScreenManager(port, sink, settings, scope, { System.currentTimeMillis() })
        val o = Owner()
        try {
            kotlinx.coroutines.runBlocking {
                m.start(o.ctx, Quality.MEDIUM)
                val l = port.listener!!
                l.onInput("""{"t":"move","x":0.2,"y":0.2}""")
                l.onInput("""{"t":"button","b":"left","down":true}""")
                l.onInput("""{"t":"move","x":0.6,"y":0.6}""")
                assertTrue(entered.await(5, java.util.concurrent.TimeUnit.SECONDS), "vuruş başlamadı")
                l.onInput("""{"t":"button","b":"right","down":true}""") // bitişten sonra gelmeli: uygulanmaz
                val stopping = scope.async { m.stop(o.ctx) }
                Thread.sleep(200)
                assertEquals(listOf("start>"), log.toList(), "end, süren hareketi beklemeden vuruşu kapattı")
                release.countDown()
                stopping.await()
                Thread.sleep(100)
                assertEquals(listOf("start>", "<start", "StrokeEnd"), log.toList())
            }
        } finally {
            release.countDown()
            scope.coroutineContext[kotlinx.coroutines.Job]?.cancel()
        }
    }

    @Test
    fun projectionLostDuringSetupEndsStream() = runTest {
        // Projeksiyon kurulum sırasında (open sürerken) durursa olayı dinleyen henüz yoktur;
        // yayın siyah görüntüyle kalmamalı.
        port.projection = true
        port.onOpen = {
            port.projection = false
            port.revokedFlow.tryEmit(Unit) // dinleyen yok: kaybolur
        }
        val m = manager()
        val o = Owner()
        started(m, o)
        runCurrent()
        assertEquals("projection_revoked", o.event("screen.stopped").data!!["reason"]!!.jsonPrimitive.content)
        assertTrue(port.session!!.closed)
    }

    @Test
    fun inputGoesToGestures() = runTest {
        val m = manager()
        started(m, Owner())
        port.listener!!.onInput("""{"t":"button","b":"right","down":true}""")
        port.listener!!.onInput("bozuk")
        runCurrent()
        assertEquals(listOf<Gesture>(Gesture.Global(GlobalAction.BACK)), gestures.toList())
    }

    @Test
    fun configureChangesQuality() = runTest {
        val m = manager()
        val o = Owner()
        started(m, o)
        val r = m.configure(o.ctx, Quality.HIGH)
        assertEquals("setQuality:high:1080x2400", port.calls.last())
        assertEquals("h264_hw", r["encoder"]!!.jsonPrimitive.content)
        assertEquals(2400, r["height"]!!.jsonPrimitive.int)
    }

    @Test
    fun stopDuringConsentEndsStartPromptly() = runTest {
        val m = manager()
        val o = Owner()
        val r = async { runCatching { m.start(o.ctx, Quality.LOW) } }
        runCurrent()
        m.stop(o.ctx)
        runCurrent()
        assertTrue("consentCancelled" in port.calls)
        val e = r.await().exceptionOrNull() as RpcException
        assertEquals("not_streaming", reason(e))
        assertEquals(0L, testScheduler.currentTime, "60 sn beklenmez")
    }

    @Test
    fun gestureErrorDoesNotKillStream() = runTest {
        var fail = true
        val m = ScreenManager(
            port, { g -> if (fail) { fail = false; error("addStroke") }; gestures += g; true },
            settings, backgroundScope, { testScheduler.currentTime },
        )
        started(m, Owner())
        port.listener!!.onInput("""{"t":"button","b":"right","down":true}""")
        port.listener!!.onInput("""{"t":"button","b":"middle","down":true}""")
        runCurrent()
        assertEquals(listOf<Gesture>(Gesture.Global(GlobalAction.HOME)), gestures.toList())
    }
}
