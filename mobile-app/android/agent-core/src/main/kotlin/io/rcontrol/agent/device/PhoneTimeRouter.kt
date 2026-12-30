package io.rcontrol.agent.device

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.optLong
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull

/** Dijital dengenin telefondaki günlük süresi. Değişiklikler olmuyorsa false döner. */
interface PhoneTimePort {
    /** Telefonda "Süreyi başka cihazdan ayarla" açık. */
    val allowed: Boolean

    /** Dijital denge sözleşmesindeki nesne; burada çözülmez. */
    fun view(): JsonObject
    fun set(days: List<Int>, from: Int, to: Int, apps: Set<String>): Boolean
    fun give(minutes: Int): Boolean
    fun free(on: Boolean): Boolean

    /** Paket ve ad. */
    fun apps(): List<Pair<String, String>>
}

/** `balance.phone.*` (protocol/README.md §5.26, ADR-0111). Misafire kapalıdır. */
class PhoneTimeRouter(private val port: PhoneTimePort?, private val next: Router) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (port == null || !req.method.startsWith("balance.phone.")) return next.handle(conn, req)
        if (conn.clientId == null || conn.guest) throw RpcException(ErrorCodes.UNAUTHORIZED, "bu cihaz eşleşmemiş")
        return withContext(Dispatchers.IO) { answer(port, req) }
    }

    private fun answer(port: PhoneTimePort, req: Request): JsonObject {
        val p = req.params
        fun int(key: String) = p.optLong(key)?.takeIf { it in Int.MIN_VALUE..Int.MAX_VALUE }?.toInt() ?: throw invalidParams("$key gerekli")
        fun list(key: String) = (p?.get(key) as? JsonArray)?.map { it as? JsonPrimitive ?: throw invalidParams(key) } ?: throw invalidParams("$key gerekli")
        fun change(f: () -> Boolean): JsonObject {
            if (!port.allowed) {
                throw RpcException(
                    ErrorCodes.PERMISSION_DENIED, "Bu telefona süre koyma kapalı",
                    JsonObject(mapOf("reason" to JsonPrimitive("phone_time_off"))),
                )
            }
            if (!f()) throw invalidParams("süre geçersiz ya da konmuş süre yok")
            return port.view()
        }
        return when (req.method) {
            "balance.phone.get" -> port.view()
            "balance.phone.set" -> {
                val days = list("days").map { it.intOrNull ?: throw invalidParams("days") }
                val apps = list("apps").map { if (it.isString) it.content else throw invalidParams("apps") }.toSet()
                val (from, to) = int("from") to int("to")
                change { port.set(days, from, to, apps) }
            }
            "balance.phone.give" -> int("minutes").let { m -> change { port.give(m) } }
            "balance.phone.free" -> (p.optBool("on") ?: throw invalidParams("on gerekli")).let { on -> change { port.free(on) } }
            "balance.phone.apps" -> buildJsonObject {
                put("apps", JsonArray(port.apps().map { (id, name) ->
                    JsonObject(mapOf("id" to JsonPrimitive(id), "name" to JsonPrimitive(name)))
                }))
            }
            else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}")
        }
    }
}
