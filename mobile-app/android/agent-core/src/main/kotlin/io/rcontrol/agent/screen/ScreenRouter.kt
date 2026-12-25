package io.rcontrol.agent.screen

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.optLong
import io.rcontrol.agent.server.optString
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * `screen.*` (protocol/README.md §5.10 "Android"); diğer metotlar [next]'e. [m] null ise
 * (ekran yayını yok) `screen.*` → `unavailable {reason: "unsupported"}`.
 */
class ScreenRouter(private val m: ScreenManager?, private val next: Router) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (!req.method.startsWith("screen.")) return next.handle(conn, req)
        if (req.method == "screen.elevate") throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}")
        val m = m ?: throw reasonError(ErrorCodes.UNAVAILABLE, "Ekran yayını bu cihazda kullanılamıyor", "unsupported")
        val p = req.params
        return when (req.method) {
            "screen.monitors" -> m.monitors()
            "screen.start" -> {
                checkMonitor(p)
                val q = quality(p) ?: Quality.MEDIUM
                if (p.optBool("hideIndicator") == true) {
                    throw reasonError(ErrorCodes.PERMISSION_DENIED, "Telefonda gösterge gizlenemez", "indicator_not_allowed")
                }
                m.start(conn, q)
            }
            "screen.answer" -> {
                val sdp = p.optString("sdp")?.takeIf { it.isNotEmpty() } ?: throw invalidParams("sdp gerekli")
                m.answer(conn, sdp)
                EMPTY
            }
            "screen.configure" -> {
                checkMonitor(p)
                m.configure(conn, quality(p))
            }
            "screen.record" -> {
                m.record(conn, p.optBool("active") ?: throw invalidParams("active gerekli"))
                EMPTY
            }
            "screen.stop" -> {
                m.stop(conn)
                EMPTY
            }
            else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}")
        }
    }

    private fun checkMonitor(p: JsonObject?) {
        val mon = p.optLong("monitor") ?: return
        if (mon != 0L) throw invalidParams("telefonda yalnız monitör 0 var")
    }

    private fun quality(p: JsonObject?): Quality? {
        val s = p.optString("quality") ?: return null
        return Quality.parse(s) ?: throw invalidParams("quality low, medium ya da high olmalı")
    }

    private companion object {
        val EMPTY = JsonObject(emptyMap())
    }
}
