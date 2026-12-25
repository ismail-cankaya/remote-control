package io.rcontrol.agent.screen

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.util.Collections
import java.util.WeakHashMap

/**
 * Android ekran yayını durum makinesi (ADR-0030, protocol/README.md §5.10 "Android"):
 * tek yayın, onay (60 sn), teklif sonrası 15 sn, ICE 10 sn toleransı, "açık tut", döndürme.
 * Yayının WebRTC/giriş/döndürme olayları tek bir eşyordamda sırayla işlenir.
 */
class ScreenManager(
    private val port: ScreenPort,
    private val gestures: GestureSink,
    private val settings: ScreenSettings,
    private val scope: CoroutineScope,
    private val now: () -> Long,
    private val viewerName: (ConnectionContext) -> String = { it.clientId ?: "?" },
    private val answerTimeoutMs: Long = 15_000,
    private val iceGraceMs: Long = 10_000,
    private val consentTimeoutMs: Long = 60_000,
) {
    private sealed interface State
    private object Idle : State
    private class Consenting(val owner: ConnectionContext) : State {
        /** Telefondaki onay beklemesi; yayın durdurulunca ya da bağlantı kapanınca iptal edilir. */
        @Volatile
        var wait: Deferred<Consent>? = null
    }

    private sealed interface Item {
        data class Input(val raw: String) : Item
        data class Display(val size: DisplaySize) : Item
        data class IceState(val s: Ice) : Item
    }

    private inner class Streaming(val owner: ConnectionContext, var quality: Quality) : State {
        val mapper = GestureMapper({ port.displaySize() }, now)
        val items = Channel<Item>(capacity = 512)
        val jobs = mutableListOf<Job>()
        lateinit var session: MediaSession
        var connected = false
        var grace: Job? = null

        /** Yakalamanın kurulduğu ekran boyutu; aynı boyutla gelen değişim yok sayılır. */
        var display: DisplaySize? = null

        /** [mapper] ve hareket uygulaması tek sırada: giriş döngüsü ile [end] yarışmasın. */
        val gestureLock = Mutex()

        /** [gestureLock] altında: yayın bitti, gelen giriş uygulanmaz. */
        var ended = false
    }

    private val mutex = Mutex()
    private var state: State = Idle
    private val watched = Collections.newSetFromMap(WeakHashMap<ConnectionContext, Boolean>())

    fun monitors(): JsonObject {
        val d = port.displaySize()
        return buildJsonObject {
            put(
                "monitors",
                JsonArray(
                    listOf(
                        buildJsonObject {
                            put("index", 0)
                            put("name", "Telefon ekranı")
                            put("x", 0)
                            put("y", 0)
                            put("width", d.width)
                            put("height", d.height)
                            put("primary", true)
                        },
                    ),
                ),
            )
        }
    }

    suspend fun start(owner: ConnectionContext, q: Quality): JsonObject {
        val consenting = Consenting(owner)
        mutex.withLock {
            if (state !== Idle) throw reasonError(ErrorCodes.UNAVAILABLE, "Başka bir ekran yayını sürüyor", "busy")
            state = consenting
            if (watched.add(owner)) owner.invokeOnClose { scope.launch { connClosed(owner) } }
        }
        port.setAwake(true)
        var granted = false
        try {
            if (!port.hasProjection()) {
                val auto = settings.autoConsent() && !owner.guest // misafirde onayı hep telefonun sahibi verir
                owner.send(Event("screen.consentPending", buildJsonObject { put("auto", auto) }))
                val w = scope.async { port.requestConsent(auto, viewerName(owner)) }
                consenting.wait = w
                if (mutex.withLock { state !== consenting }) w.cancel()
                val c = try {
                    withTimeoutOrNull(consentTimeoutMs) { w.await() } ?: Consent.TIMEOUT.also { w.cancel() }
                } catch (e: CancellationException) {
                    // Bekleme iptal edildi (stop / bağlantı kapandı); çağrının kendisi sürüyorsa.
                    if (!currentCoroutineContext().isActive) throw e
                    throw notStreaming()
                }
                when (c) {
                    Consent.GRANTED -> granted = true
                    Consent.DENIED -> throw reasonError(ErrorCodes.PERMISSION_DENIED, "Telefonda reddedildi", "consent_denied")
                    Consent.TIMEOUT -> throw reasonError(ErrorCodes.PERMISSION_DENIED, "Telefonda onay verilmedi", "consent_timeout")
                }
            }
            if (mutex.withLock { state !== consenting }) throw notStreaming()
            val s = Streaming(owner, q)
            val display = port.displaySize()
            s.display = display
            s.session = port.open(q, targetSize(display, q), viewerName(owner), listener(s))
            val ok = mutex.withLock {
                if (state === consenting) {
                    state = s
                    true
                } else {
                    false
                }
            }
            if (!ok) {
                s.session.close()
                throw notStreaming()
            }
            launchJobs(s)
            return buildJsonObject {
                put("sdp", s.session.offerSdp)
                put("encoder", s.session.encoder)
                put("width", s.session.size.width)
                put("height", s.session.size.height)
                put("fps", 30)
            }
        } catch (e: Throwable) {
            val wasOurs = mutex.withLock {
                (state === consenting).also { if (it) state = Idle }
            }
            if (wasOurs) port.setAwake(false)
            // Sahibi giderken verilen onay: "açık tut" kapalıysa projeksiyon bekletilmez.
            if (granted && !settings.keepSharing() && mutex.withLock { state === Idle }) port.stopProjection()
            if (e is RpcException) throw e
            throw RpcException(ErrorCodes.INTERNAL, "Ekran yayını başlatılamadı: ${e.message}")
        }
    }

    suspend fun answer(owner: ConnectionContext, sdp: String) {
        val s = owned(owner)
        try {
            s.session.answer(sdp)
        } catch (e: IllegalArgumentException) {
            throw RpcException(ErrorCodes.INVALID_PARAMS, "SDP çözülemedi")
        }
    }

    suspend fun configure(owner: ConnectionContext, q: Quality?): JsonObject {
        val s = owned(owner)
        val quality = q ?: s.quality
        s.quality = quality
        val size = s.session.setQuality(quality, targetSize(port.displaySize(), quality))
        return buildJsonObject {
            put("encoder", s.session.encoder)
            put("width", size.width)
            put("height", size.height)
        }
    }

    /** İzleyen kaydı açar ya da kapatır; durum telefonun bildiriminde görünür. */
    suspend fun record(owner: ConnectionContext, on: Boolean) {
        val s = owned(owner)
        when (val why = s.session.record(on)) {
            null -> Unit
            "no_indicator" -> throw reasonError(ErrorCodes.UNAVAILABLE, "Telefonda bildirimler kapalı; kayıt yazısı gösterilemiyor", why)
            else -> throw reasonError(ErrorCodes.UNAVAILABLE, "Bu telefonda ekran kaydedilemiyor", why)
        }
    }

    suspend fun stop(owner: ConnectionContext) {
        val cur = mutex.withLock { state }
        when {
            cur is Streaming && cur.owner === owner -> end(cur, "client")
            cur is Consenting && cur.owner === owner -> abortConsent(cur)
            else -> throw notStreaming()
        }
    }

    /** Misafirin süresi doldu; yayını nedeniyle biter. */
    suspend fun expire(owner: ConnectionContext) {
        val cur = mutex.withLock { state }
        if (cur is Streaming && cur.owner === owner) end(cur, "guest_expired")
        if (cur is Consenting && cur.owner === owner) abortConsent(cur)
    }

    /** Kumanda bağlantısı kapandı: yayın sessizce biter, bekleyen onay bırakılır. */
    suspend fun connClosed(owner: ConnectionContext) {
        val cur = mutex.withLock { state }
        if (cur is Streaming && cur.owner === owner) end(cur, "connection")
        if (cur is Consenting && cur.owner === owner) abortConsent(cur)
    }

    private suspend fun abortConsent(c: Consenting) {
        val ours = mutex.withLock { (state === c).also { if (it) state = Idle } }
        c.wait?.cancel()
        if (ours) port.setAwake(false)
    }

    private suspend fun owned(owner: ConnectionContext): Streaming {
        val cur = mutex.withLock { state }
        if (cur is Streaming && cur.owner === owner) return cur
        throw notStreaming()
    }

    private fun listener(s: Streaming) = object : StreamListener {
        override fun onIce(st: Ice) {
            s.items.trySend(Item.IceState(st))
        }

        override fun onInput(raw: String) {
            s.items.trySend(Item.Input(raw))
        }
    }

    private fun launchJobs(s: Streaming) {
        s.jobs += scope.launch {
            for (it in s.items) {
                // Tek bir olayın hatası (ör. Android'in reddettiği hareket, kapanmış bağlantı)
                // yayını ve süreci düşürmez.
                try {
                    handle(s, it)
                } catch (e: CancellationException) {
                    throw e
                } catch (_: Exception) {
                }
            }
        }
        s.jobs += scope.launch(start = CoroutineStart.UNDISPATCHED) {
            port.displayChanges.collect { s.items.trySend(Item.Display(it)) }
        }
        s.jobs += scope.launch(start = CoroutineStart.UNDISPATCHED) {
            port.projectionRevoked.first()
            end(s, "projection_revoked")
        }
        // Kurulum sırasında (dinleyen yokken) duran projeksiyonun olayı kaçmış olabilir;
        // dinleyici kurulduktan sonra durum bir kez denetlenir: yayın siyah görüntüyle kalmaz.
        if (!port.hasProjection()) s.jobs += scope.launch { end(s, "projection_revoked") }
        s.jobs += scope.launch {
            delay(answerTimeoutMs)
            if (!s.connected) end(s, "error")
        }
    }

    private suspend fun handle(s: Streaming, item: Item) {
        when (item) {
            is Item.Input -> {
                if (s.owner.guest) return // misafir yalnız izler
                val m = parseInput(item.raw) ?: return
                s.gestureLock.withLock {
                    if (!s.ended) s.mapper.on(m).forEach { gestures.perform(it) }
                }
            }
            is Item.Display -> {
                // `onDisplayChanged` boyut değişmeden de gelir (parlaklık, yenileme hızı).
                if (item.size == s.display) return
                s.display = item.size
                s.gestureLock.withLock {
                    if (!s.ended) s.mapper.cancel().forEach { gestures.perform(it) }
                }
                val size = s.session.setQuality(s.quality, targetSize(item.size, s.quality))
                s.owner.send(
                    Event(
                        "screen.resized",
                        buildJsonObject {
                            put("width", size.width)
                            put("height", size.height)
                        },
                    ),
                )
            }
            is Item.IceState -> when (item.s) {
                Ice.CONNECTED -> {
                    s.connected = true
                    s.grace?.cancel()
                    s.grace = null
                }
                Ice.DISCONNECTED -> if (s.grace == null) {
                    s.grace = scope.launch {
                        delay(iceGraceMs)
                        end(s, "ice")
                    }
                }
                Ice.FAILED, Ice.CLOSED -> end(s, "ice")
            }
        }
    }

    /** Yayını bitirir; sahibine (bağlantı kapanmadıysa) `screen.stopped` gönderir. */
    private suspend fun end(s: Streaming, reason: String) {
        val ours = mutex.withLock { (state === s).also { if (it) state = Idle } }
        if (!ours) return
        // Süren hareket bitince vuruş kapanır; sonra gelen giriş uygulanmaz.
        s.gestureLock.withLock {
            s.ended = true
            s.mapper.cancel().forEach { gestures.perform(it) }
        }
        runCatching { s.session.close() }
        port.setAwake(false)
        if (!settings.keepSharing()) port.stopProjection()
        if (reason != "connection") {
            runCatching { s.owner.send(Event("screen.stopped", buildJsonObject { put("reason", reason) })) }
        }
        s.items.close()
        s.grace?.cancel()
        s.jobs.forEach { it.cancel() }
    }

    private fun notStreaming() = reasonError(ErrorCodes.UNAVAILABLE, "Ekran yayını yok", "not_streaming")
}

/** `data: {reason}` taşıyan protokol hatası. */
fun reasonError(code: String, message: String, reason: String) =
    RpcException(code, message, JsonObject(mapOf("reason" to JsonPrimitive(reason))))
