package io.rcontrol.agent.lock

import io.rcontrol.agent.pairing.PairedStore
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.string
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Kumandanın `lock.*` istekleri (protocol/README.md §5.25, ADR-0108). */
class LockRouter(
    private val lock: PhoneLock,
    private val store: PairedStore,
    private val alert: (to: List<LockManager>, what: String) -> Unit,
    private val next: Router,
) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (!req.method.startsWith("lock.")) return next.handle(conn, req)
        val id = conn.clientId ?: throw RpcException(ErrorCodes.UNAUTHORIZED, "bu cihaz eşleşmemiş")
        return withContext(Dispatchers.IO) { answer(id, req) }
    }

    private fun answer(id: String, req: Request): JsonObject {
        val paired = store.list().filter { !it.guest }.map { LockManager(it.clientId, it.name) }
        fun device(client: String) = paired.firstOrNull { it.id == client } ?: throw invalidParams("eşleşmiş cihaz bulunamadı")
        val p = req.params
        when (req.method) {
            "lock.get" -> {}
            "lock.set" -> lock.ask(
                device(id),
                p?.get("functions")?.let { f ->
                    (f as? JsonArray)?.map { (it as? JsonPrimitive)?.content ?: throw invalidParams("functions") }?.toSet()
                        ?: throw invalidParams("functions")
                },
            )
            "lock.cancel" -> lock.cancel(id)
            "lock.permit" -> lock.permit(id, p.optBool("allow") ?: throw invalidParams("allow gerekli"))
            "lock.code" -> {
                val code = lock.newCode(id)
                return JsonObject(lock.view(id, paired) + ("code" to JsonPrimitive(code)))
            }
            "lock.manager" -> {
                val on = p.optBool("on") ?: throw invalidParams("on gerekli")
                val who = p.string("id")
                lock.setManager(id, if (on) device(who) else LockManager(who, ""), on)
            }
            "lock.remove" -> alert(lock.remove(id), "off")
            else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}")
        }
        return lock.view(id, paired)
    }
}
