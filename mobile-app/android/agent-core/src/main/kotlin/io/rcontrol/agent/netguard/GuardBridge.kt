package io.rcontrol.agent.netguard

import io.rcontrol.agent.protocol.MAX_MESSAGE_BYTES
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicLong
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeSource

/** Ayrı kurulan Güvenlik ağı motoruna giden yerel yol (Android'de Binder; ADR-0087). */
interface GuardEngine {
    fun installed(): Boolean

    /** Bağlanamazsa [IOException]. [onEvent] motorun olay satırlarıdır. */
    suspend fun connect(onEvent: (String) -> Unit): GuardConnection
}

interface GuardConnection {
    /** Tek satırlık istek zarfının yanıtı; yol koptuysa [IOException]. */
    suspend fun call(line: String): String

    /** Bağlantı kopana kadar bekler. */
    suspend fun lost()
    fun close()
}

/** İsteği yapan; motor yetkiyi buna göre denetler. */
data class GuardFrom(
    val id: String = "", val name: String = "", val local: Boolean = false, val proof: Boolean = false, val bridge: Boolean = false,
) {
    fun json() = buildJsonObject {
        if (id.isNotEmpty()) put("id", JsonPrimitive(id))
        if (name.isNotEmpty()) put("name", JsonPrimitive(name))
        if (local) put("local", JsonPrimitive(true))
        if (proof) put("proof", JsonPrimitive(true))
        if (bridge) put("bridge", JsonPrimitive(true))
    }
}

/** Motorun reddi. */
class GuardRefused(val code: String, message: String, val data: JsonObject? = null) : Exception(message)

/** Motora ulaşılamıyor; [update]: sözleşme sürümleri uyuşmuyor. */
class GuardUnavailable(val update: Boolean = false) : Exception()

const val GUARD_ABSENT = "absent"
const val GUARD_STOPPED = "stopped"
const val GUARD_UPDATE = "update"
const val GUARD_READY = "ready"

/** [update]: güncellenecek olan, `engine` ya da `app`. */
data class GuardInfo(val state: String, val update: String = "", val engine: String = "")

/**
 * Motora tek bağlantıyı açık tutar; Windows'taki `internal/netguard` ile aynı davranış. Kuralları
 * motor saklar; burada yalnız yöneticilerin kimlikleri durur (motor yokken kime haber verileceği).
 */
class GuardBridge(
    private val engine: GuardEngine,
    private val file: File,
    private val paired: () -> List<Pair<String, String>>,
    /** Durum, kurallar ya da yönetici değişti. */
    private val changed: (to: Set<String>) -> Unit,
    private val alert: (to: Set<String>, what: String) -> Unit,
    /** Motor kaldırıldı ve yöneticilere bildirildi. */
    private val removed: () -> Unit = {},
    private val redial: Duration = 5.seconds,
    private val lostAfter: Duration = 90.seconds,
) {
    private val lock = Any()
    private val poke = Channel<Unit>(Channel.CONFLATED)
    private val ids = AtomicLong()
    private var conn: GuardConnection? = null
    private var managers: Set<String> = readManagers()

    @Volatile
    var info = GuardInfo(if (engine.installed()) GUARD_STOPPED else GUARD_ABSENT)
        private set

    fun known(): Set<String> = synchronized(lock) { managers }
    fun isManager(id: String?) = id != null && id in known()

    /** Eşleşmeler değişince çağrılır. */
    fun refresh() {
        poke.trySend(Unit)
    }

    fun start(scope: CoroutineScope) = scope.launch { run() }

    private suspend fun run() {
        var lostSince = TimeSource.Monotonic.markNow()
        var told = false
        while (true) {
            try {
                val c = engine.connect(::event)
                try {
                    serve(c)
                } finally {
                    synchronized(lock) { conn = null }
                    c.close()
                }
                lostSince = TimeSource.Monotonic.markNow()
                told = false
            } catch (_: IOException) {
                // kurulu değil ya da açılamadı
            } catch (_: GuardRefused) {
                // konuşulamıyor
            } catch (_: GuardUnavailable) {
                // yanıt vermiyor
            }
            val gone = !engine.installed()
            setInfo(GuardInfo(if (gone) GUARD_ABSENT else GUARD_STOPPED))
            if (!told && lostSince.elapsedNow() >= lostAfter) {
                told = true
                known().let { if (it.isNotEmpty()) alert(it, if (gone) "removed" else "stopped") }
                if (gone) {
                    setManagers(emptySet()) // her açılışta yeniden bildirilmesin
                    removed()
                }
            }
            withTimeoutOrNull(redial) { poke.receive() } // kurulunca hemen bağlanılır
            delay(1) // art arda gelen haberler döngüyü doldurmasın
        }
    }

    private suspend fun serve(c: GuardConnection) = coroutineScope {
        val gone = async { c.lost() }
        try {
            val h = request(c, "netguard.hello", GuardFrom(bridge = true), null) as? JsonObject ?: throw IOException("hello")
            val name = h.text("engine")
            val next = when {
                (h.int("contract") ?: 0) < VERSION -> GuardInfo(GUARD_UPDATE, "engine", name)
                (h.int("minContract") ?: 0) > VERSION -> GuardInfo(GUARD_UPDATE, "app", name)
                else -> GuardInfo(GUARD_READY, engine = name)
            }
            val ready = next.state == GUARD_READY
            if (ready) {
                sendDevices(c)
                synchronized(lock) { conn = c }
            }
            setInfo(next)
            while (select { gone.onAwait { false }; poke.onReceive { true } }) if (ready) sendDevices(c)
        } finally {
            gone.cancel()
        }
    }

    private suspend fun sendDevices(c: GuardConnection) {
        val list = JsonArray(paired().map { (id, name) ->
            buildJsonObject {
                put("id", JsonPrimitive(id))
                put("name", JsonPrimitive(name))
            }
        })
        val r = request(c, "netguard.devices", GuardFrom(bridge = true), JsonObject(mapOf("paired" to list)))
        setManagers(names((r as? JsonObject)?.get("managers")))
    }

    private fun event(line: String) {
        val m = parse(line) ?: return
        when (m.text("event")) {
            "netguard.changed" -> {
                refresh() // yönetici değişmiş olabilir
                changed(known())
            }
            "netguard.alert" -> {
                val what = (m["data"] as? JsonObject)?.text("what").orEmpty()
                val to = known()
                if (what.length in 1..40 && to.isNotEmpty()) alert(to, what)
            }
        }
    }

    /** İsteği motora iletir: [GuardRefused] motorun reddi, [GuardUnavailable] ulaşılamıyor. */
    suspend fun call(method: String, from: GuardFrom, params: JsonObject?): JsonElement {
        if (info.state == GUARD_UPDATE) throw GuardUnavailable(update = true)
        val c = synchronized(lock) { conn } ?: throw GuardUnavailable()
        return request(c, method, from, params)
    }

    private suspend fun request(c: GuardConnection, method: String, from: GuardFrom, params: JsonObject?): JsonElement {
        val line = buildJsonObject {
            put("v", JsonPrimitive(VERSION))
            put("id", JsonPrimitive(ids.incrementAndGet()))
            put("method", JsonPrimitive(method))
            put("from", from.json())
            if (params != null) put("params", params)
        }.toString()
        if (line.length >= MAX_LINE) throw GuardRefused("invalid", "istek çok büyük")
        val answer = try {
            withTimeoutOrNull(CALL_TIMEOUT) { c.call(line) }
        } catch (_: IOException) {
            null
        }
        val m = parse(answer ?: throw GuardUnavailable()) ?: throw GuardUnavailable()
        (m["error"] as? JsonObject)?.let { throw GuardRefused(it.text("code"), it.text("message"), it["data"] as? JsonObject) }
        return m["result"] ?: JsonNull
    }

    private fun setInfo(next: GuardInfo) {
        if (info == next) return
        info = next
        changed(known())
    }

    private fun setManagers(next: Set<String>) {
        val old = synchronized(lock) { managers.also { managers = next } }
        if (old == next) return
        runCatching {
            file.writeText(JsonObject(mapOf("managers" to JsonArray(next.map(::JsonPrimitive)))).toString())
        }
        changed(old + next) // görevi biten de öğrensin
    }

    private fun readManagers(): Set<String> =
        runCatching { names(parse(file.readText())?.get("managers")) }.getOrDefault(emptySet())

    private companion object {
        /** Konuşulan sözleşme sürümü. */
        const val VERSION = 1
        const val MAX_LINE = MAX_MESSAGE_BYTES
        val CALL_TIMEOUT = 10.seconds

        fun parse(s: String): JsonObject? = try {
            Json.parseToJsonElement(s) as? JsonObject
        } catch (_: SerializationException) {
            null
        }

        fun JsonObject.text(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull.orEmpty()
        fun JsonObject.int(k: String) = (this[k] as? JsonPrimitive)?.intOrNull
        fun names(e: JsonElement?) = (e as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.toSet()
    }
}
