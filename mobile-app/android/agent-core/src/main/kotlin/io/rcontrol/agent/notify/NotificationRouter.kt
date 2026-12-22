package io.rcontrol.agent.notify

import io.rcontrol.agent.device.Permissions
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.optLong
import io.rcontrol.agent.server.optString
import io.rcontrol.agent.server.string
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.util.Base64

/** `notification.*` metotları (§5.14); [hub] null ise desteklenmez. Her çağrıda izin denetlenir. */
class NotificationRouter(
    private val hub: NotificationHub?,
    private val permissions: () -> Permissions,
    private val next: Router,
) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (hub == null || !req.method.startsWith("notification.")) return next.handle(conn, req)
        val p = req.params
        return when (req.method) {
            "notification.subscribe" -> {
                if (p.optBool("on") ?: throw invalidParams("on gerekli")) {
                    checkAllowed()
                    hub.subscribe(conn)
                } else {
                    hub.unsubscribe(conn) // kapatmak her zaman serbest
                }
                EMPTY
            }
            "notification.list" -> {
                checkAllowed()
                buildJsonObject { put("items", JsonArray(hub.list())) }
            }
            "notification.dismiss" -> {
                checkAllowed()
                val key = p.string("key")
                // Paylaşılmayan bildirim yokmuş gibidir: kumanda gizli olanı kapatamaz, yoklayamaz.
                val item = hub.find(key) ?: return EMPTY
                if (!item.clearable) {
                    throw RpcException(ErrorCodes.UNAVAILABLE, "Bu bildirim kapatılamaz", reason("not_clearable"))
                }
                hub.cancel(key)
                EMPTY
            }
            "notification.action" -> {
                checkAllowed()
                if (!hub.settings().actions) {
                    throw RpcException(
                        ErrorCodes.PERMISSION_DENIED, "Bilgisayardan yanıt bu telefonda kapalı", reason("actions_not_allowed"),
                    )
                }
                val item = hub.find(p.string("key")) ?: throw gone()
                val index = p.optLong("index") ?: throw invalidParams("index gerekli")
                val label = p.string("label")
                // Kumandanın gördüğü bildirim değiştiyse yanıt başka kişiye gidebilir.
                if (item.title != p.string("title")) throw gone()
                val action = item.actions.firstOrNull { it.index.toLong() == index && it.label == label } ?: throw gone()
                val text = p.optString("text")
                if (action.reply != (text != null)) throw invalidParams("text yalnız yanıt düğmesinde ve gerekli")
                if (text != null && (text.isBlank() || text.length > MAX_REPLY)) throw invalidParams("text 1-$MAX_REPLY karakter olmalı")
                when (hub.act(item.key, action, text)) {
                    null -> EMPTY
                    ActionFailure.GONE -> throw gone()
                    ActionFailure.LOCKED -> throw RpcException(
                        ErrorCodes.UNAVAILABLE, "Bu düğme için telefonun kilidini açın", reason("locked"),
                    )
                }
            }
            "notification.icons" -> {
                checkAllowed()
                val packages = (p?.get("packages") as? JsonArray)
                    ?.map { (it as? JsonPrimitive)?.takeIf { v -> v.isString }?.content ?: throw invalidParams("packages metin listesi olmalı") }
                    ?: throw invalidParams("packages gerekli")
                if (packages.size !in 1..MAX_ICONS) throw invalidParams("packages 1-$MAX_ICONS olmalı")
                buildJsonObject {
                    put("icons", buildJsonObject {
                        packages.distinct().forEach { name ->
                            val png = hub.icon(name)
                            put(name, if (png == null) JsonNull else JsonPrimitive(Base64.getEncoder().encodeToString(png)))
                        }
                    })
                }
            }
            else -> next.handle(conn, req)
        }
    }

    private fun checkAllowed() {
        val p = permissions()
        if (!p.notificationSharing) {
            throw RpcException(
                ErrorCodes.PERMISSION_DENIED, "Bildirim paylaşımı bu telefonda kapalı", reason("notifications_not_allowed"),
            )
        }
        if (!p.notificationAccess) {
            throw RpcException(
                ErrorCodes.PERMISSION_DENIED, "Telefonda bildirim erişimi verilmedi", reason("notification_access"),
            )
        }
    }

    private fun gone() = RpcException(ErrorCodes.CONFLICT, "Bildirim değişmiş ya da kapanmış", reason("changed"))

    private companion object {
        const val MAX_ICONS = 24
        const val MAX_REPLY = 4000
        val EMPTY = JsonObject(emptyMap())
        fun reason(r: String) = JsonObject(mapOf("reason" to JsonPrimitive(r)))
    }
}
