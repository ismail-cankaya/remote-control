package io.rcontrol.agent.camera

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.screen.reasonError
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optLong
import io.rcontrol.agent.server.optString
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * `camera.*` (protocol/README.md §5.16); diğer metotlar [next]'e. [m] null ya da telefonda kamera
 * yoksa `unavailable {reason: "unsupported"}`.
 */
class CameraRouter(private val m: CameraManager?, private val next: Router) : Router {
    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        if (!req.method.startsWith("camera.")) return next.handle(conn, req)
        val m = m?.takeIf { it.facings().isNotEmpty() }
            ?: throw reasonError(ErrorCodes.UNAVAILABLE, "Bu telefonda kamera kullanılamıyor", "unsupported")
        val p = req.params
        return when (req.method) {
            "camera.start" -> m.start(conn)
            "camera.answer" -> {
                val sdp = p.optString("sdp")?.takeIf { it.isNotEmpty() } ?: throw invalidParams("sdp gerekli")
                m.answer(conn, sdp)
                EMPTY
            }
            "camera.configure" -> m.configure(
                conn,
                p.optString("facing")?.let { Facing.parse(it) ?: throw invalidParams("facing front ya da back olmalı") },
                p.optString("resolution")?.let {
                    CameraResolution.parse(it) ?: throw invalidParams("resolution 720p ya da 1080p olmalı")
                },
                p.optLong("rotation")?.let { r ->
                    r.toInt().takeIf { r in 0..270 && it in CameraConfig.ROTATIONS }
                        ?: throw invalidParams("rotation 0, 90, 180 ya da 270 olmalı")
                },
            )
            "camera.stop" -> {
                m.stop(conn)
                EMPTY
            }
            else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}")
        }
    }

    private companion object {
        val EMPTY = JsonObject(emptyMap())
    }
}
