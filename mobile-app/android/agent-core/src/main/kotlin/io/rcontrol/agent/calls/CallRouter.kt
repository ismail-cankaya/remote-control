package io.rcontrol.agent.calls

import io.rcontrol.agent.device.Permissions
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.string
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** `call.*` metotları (§5.17); [hub] null ise desteklenmez. Her çağrıda izin denetlenir. */
class CallRouter(
    private val hub: CallHub?,
    private val permissions: () -> Permissions,
    private val next: Router,
) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (hub == null) return next.handle(conn, req)
        return when (req.method) {
            "call.subscribe" -> {
                if (req.params.optBool("on") ?: throw invalidParams("on gerekli")) {
                    checkAllowed()
                    JsonObject(mapOf("calls" to JsonArray(hub.subscribe(conn))))
                } else {
                    hub.unsubscribe(conn) // kapatmak her zaman serbest
                    JsonObject(mapOf("calls" to JsonArray(emptyList())))
                }
            }
            "call.silence" -> {
                checkAllowed()
                when (hub.silence(req.params.string("id"))) {
                    CallHub.Silence.DONE -> JsonObject(emptyMap())
                    CallHub.Silence.ENDED -> throw RpcException(ErrorCodes.CONFLICT, "Arama artık çalmıyor", reason("ended"))
                    CallHub.Silence.FAILED -> throw RpcException(
                        ErrorCodes.UNAVAILABLE, "Telefon zili susturmaya izin vermedi", reason("not_silenced"),
                    )
                }
            }
            "call.answer", "call.decline" -> {
                checkAllowed()
                val action = if (req.method == "call.answer") CallAction.ANSWER else CallAction.DECLINE
                when (hub.act(req.params.string("id"), action)) {
                    CallHub.Act.DONE -> JsonObject(emptyMap())
                    CallHub.Act.ENDED -> throw RpcException(ErrorCodes.CONFLICT, "Arama artık çalmıyor", reason("ended"))
                    CallHub.Act.DENIED -> throw RpcException(
                        ErrorCodes.PERMISSION_DENIED, "Bilgisayardan yanıtlama bu telefonda kapalı", reason("call_actions_not_allowed"),
                    )
                    CallHub.Act.FAILED -> throw RpcException(
                        ErrorCodes.UNAVAILABLE, "Telefon bu işlemi yapamadı", reason("not_done"),
                    )
                }
            }
            else -> next.handle(conn, req)
        }
    }

    private fun checkAllowed() {
        val p = permissions()
        if (!p.callSharing) {
            throw RpcException(ErrorCodes.PERMISSION_DENIED, "Gelen arama paylaşımı bu telefonda kapalı", reason("calls_not_allowed"))
        }
        if (!p.notificationAccess) {
            throw RpcException(ErrorCodes.PERMISSION_DENIED, "Telefonda bildirim erişimi verilmedi", reason("notification_access"))
        }
    }

    private fun reason(r: String) = JsonObject(mapOf("reason" to JsonPrimitive(r)))
}
