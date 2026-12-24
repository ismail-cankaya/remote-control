package io.rcontrol.agent.calls

import io.rcontrol.agent.notify.clip
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.server.ConnectionContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.time.Instant
import java.util.UUID

/**
 * O an çalan aramalar ve aboneler (ADR-0060). Yalnız çalan arama bellekte durur, bitince silinir.
 * Android dinleyicisi [posted], [removed] ve [refresh]'i ana iş parçacığından çağırır; hiçbiri ağ
 * beklemez. Zil en çok aramanın sonuna kadar susar: çalan arama kalmayınca eski durum geri gelir.
 */
class CallHub(
    private val port: CallPort,
    private val own: String,
    private val scope: CoroutineScope,
    /**
     * Bildirimi kalkan arama bu kadar beklenir: telefon uygulaması çalarken bildirimi kaldırıp
     * yeniden kurabilir, arama o arada bitmiş sayılmaz.
     */
    private val graceMs: Long = 1_000,
    /** Bitişi hiç görülmeyen arama en çok bu kadar çalıyor sayılır; zil sonsuza dek susuk kalmaz. */
    private val maxRingMs: Long = 120_000,
) {
    private data class Call(
        val id: String, val key: String, val packageName: String, val app: String, val caller: String, val timeMs: Long,
        val silenced: Boolean,
        /** Çalmaya başladığında telefon zaten görüşmedeydi: ses kipi yanıtlandığını göstermez. */
        val duringCall: Boolean,
        val actions: Set<CallAction>,
    ) {
        fun json(): JsonObject = buildJsonObject {
            put("id", JsonPrimitive(id))
            put("app", JsonPrimitive(app))
            put("caller", JsonPrimitive(caller))
            put("time", JsonPrimitive(Instant.ofEpochMilli(timeMs).toString()))
            put("silenced", JsonPrimitive(silenced))
            if (actions.isNotEmpty()) put("actions", JsonArray(actions.map { JsonPrimitive(it.wire) }))
        }

        override fun toString() = "Call($packageName)"
    }

    private class Subscriber(val conn: ConnectionContext) {
        val queue = Channel<Event>(MAX_PENDING)
        var job: Job? = null
    }

    private val lock = Any()
    private val calls = LinkedHashMap<String, Call>() // bildirim anahtarı → arama
    private val ending = HashMap<String, Job>() // bildirimi kalkmış, sonu beklenenler
    private val subscribers = LinkedHashMap<ConnectionContext, Subscriber>()

    /** Zil bizim isteğimizle susuk. */
    private var quiet = false

    fun posted(n: CallNotice) {
        val s = port.settings()
        synchronized(lock) {
            // Yanıtlanan aramanın bildirimi görüşme bildirimine döner: beklenmez.
            if (n.accepted(s)) put(n) else finish(n.key)
        }
    }

    fun removed(key: String) {
        synchronized(lock) {
            if (key !in calls || key in ending) return
            ending[key] = scope.launch {
                delay(graceMs)
                synchronized(lock) { if (ending[key] === coroutineContext[Job]) finish(key) }
            }
        }
    }

    /**
     * Dinleyici bağlanınca/kopunca, ajan açılınca ya da ayar değişince: telefondakiyle eşitler.
     * Paylaşım kapalıysa abonelikler de biter. Süreç susturulmuşken ölmüşse eski zil burada döner.
     */
    fun refresh() {
        val s = port.settings()
        synchronized(lock) {
            val now = if (s.enabled) port.active().filter { it.accepted(s) } else emptyList()
            val keys = now.mapTo(HashSet()) { it.key }
            calls.keys.filter { it !in keys }.forEach(::finish)
            now.forEach(::put)
            if (!s.enabled) {
                subscribers.values.forEach { it.queue.close() } // bekleyen `call.ended` yine gider
                subscribers.clear()
            }
            if (!quiet) port.restore()
        }
    }

    /** Olayları açar; o an çalan aramaları döner. */
    fun subscribe(conn: ConnectionContext): List<JsonObject> {
        val (fresh, now) = synchronized(lock) {
            val now = calls.values.map { it.json() }
            if (conn in subscribers) return now
            val s = Subscriber(conn)
            subscribers[conn] = s
            s.job = scope.launch { pump(s) }
            true to now
        }
        // Bağlantı bu arada kapandıysa da çağrılır (invokeOnClose geç kayıtta hemen çalışır).
        if (fresh) conn.invokeOnClose { unsubscribe(conn) }
        return now
    }

    fun unsubscribe(conn: ConnectionContext) {
        synchronized(lock) { subscribers.remove(conn) }?.job?.cancel()
    }

    /** Eşleştirmesi iptal edilen kumandanın abonelikleri hemen biter. */
    fun unsubscribeClient(clientId: String) {
        synchronized(lock) { subscribers.keys.filter { it.clientId == clientId } }.forEach(::unsubscribe)
    }

    fun unsubscribeAll() {
        synchronized(lock) { subscribers.keys.toList() }.forEach(::unsubscribe)
    }

    enum class Silence { DONE, ENDED, FAILED }

    /** Zil telefonun bütünü için susar: o an çalan bütün aramalar susturulmuş sayılır. */
    fun silence(id: String): Silence = synchronized(lock) {
        // Sonu beklenen de susturulur: bildirimi yalnız yeniden kuruluyor olabilir.
        val c = calls.values.firstOrNull { it.id == id } ?: return Silence.ENDED
        if (c.silenced) return Silence.DONE
        if (!port.silence()) {
            port.restore()
            return Silence.FAILED
        }
        quiet = true
        calls.values.toList().forEach { update(it.copy(silenced = true)) }
        Silence.DONE
    }

    enum class Act { DONE, ENDED, DENIED, FAILED }

    /** Yanıtlar ya da reddeder. Arama burada bitmiş sayılmaz: bildirimi değişince biter. */
    fun act(id: String, action: CallAction): Act {
        if (!port.settings().actions) return Act.DENIED
        val c = synchronized(lock) { calls.values.firstOrNull { it.id == id } } ?: return Act.ENDED
        return if (action in c.actions && port.act(c.key, action)) Act.DONE else Act.FAILED
    }

    // --- kilit içinde çağrılanlar ---

    private fun CallNotice.accepted(s: CallSettings) =
        s.enabled && (calls[key]?.let { stillRinging(it.duringCall) } ?: ringing()) && !secret && packageName != own && packageName !in s.muted && key.isNotEmpty()

    private fun put(n: CallNotice) {
        val app = clip(n.app.ifBlank { n.packageName }, MAX_APP_BYTES)
        val caller = clip(n.caller, MAX_CALLER_BYTES)
        val actions = if (port.settings().actions) n.actions else emptySet()
        // Sonu beklenen arama aynı arayanla yeniden göründüyse aynı aramadır; değilse o bitmiştir.
        val again = ending.keys.mapNotNull(calls::get)
            .firstOrNull { it.packageName == n.packageName && it.caller == caller }
        ending.keys.filter { it != again?.key }.forEach(::finish)
        // Yeni bildirim eskisi kalkmadan geldiyse kendi araması vardır; eskisi süresi dolunca biter.
        val old = calls[n.key] ?: again
        if (old == null) {
            val id = UUID.randomUUID().toString()
            update(Call(id, n.key, n.packageName, app, caller, n.timeMs, silenced = quiet, duringCall = n.inCall, actions = actions))
            scope.launch {
                delay(maxRingMs)
                synchronized(lock) { calls.values.firstOrNull { it.id == id }?.let { finish(it.key) } }
            }
            return
        }
        ending.remove(old.key)?.cancel()
        update(old.copy(key = n.key, app = app, caller = caller, actions = actions))
    }

    /** Kumandanın gördüğü değiştiyse bildirir. */
    private fun update(c: Call) {
        val old = calls.values.firstOrNull { it.id == c.id }
        val seen = old?.json()
        if (old != null && old.key != c.key) calls.remove(old.key) // bildirim yeniden kuruldu
        calls[c.key] = c
        val json = c.json()
        if (json != seen) emit(Event("call.incoming", json))
    }

    private fun finish(key: String) {
        ending.remove(key)?.cancel()
        val c = calls.remove(key) ?: return
        emit(Event("call.ended", JsonObject(mapOf("id" to JsonPrimitive(c.id)))))
        if (quiet && calls.isEmpty()) {
            quiet = false
            port.restore()
        }
    }

    private fun emit(e: Event) {
        subscribers.values.toList().forEach { s ->
            if (s.queue.trySend(e).isSuccess) return@forEach
            // Eksik olayla sürmektense bağlantı kapanır; kumanda yeniden bağlanıp durumu alır.
            subscribers.remove(s.conn)
            s.job?.cancel()
            scope.launch { runCatching { s.conn.close("arama kuyruğu doldu") } }
        }
    }

    private suspend fun pump(s: Subscriber) {
        try {
            for (e in s.queue) s.conn.send(e)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            unsubscribe(s.conn) // bağlantı koptu
        }
    }

    private companion object {
        const val MAX_PENDING = 64
        const val MAX_APP_BYTES = 256
        const val MAX_CALLER_BYTES = 256
    }
}
