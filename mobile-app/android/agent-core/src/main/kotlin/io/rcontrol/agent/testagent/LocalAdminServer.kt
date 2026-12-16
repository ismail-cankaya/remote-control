package io.rcontrol.agent.testagent

import io.ktor.http.HttpStatusCode
import io.ktor.server.application.install
import io.ktor.server.engine.EmbeddedServer
import io.ktor.server.engine.connector
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.netty.NettyApplicationEngine
import io.ktor.server.response.respond
import io.ktor.server.routing.routing
import io.ktor.server.websocket.WebSockets
import io.ktor.server.websocket.webSocket
import io.ktor.websocket.Frame
import io.ktor.websocket.readText
import io.rcontrol.agent.pairing.AdminApi
import io.rcontrol.agent.protocol.Codec
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.ErrorResponse
import io.rcontrol.agent.protocol.ProtocolException
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.protocol.Response
import io.rcontrol.agent.protocol.RpcError
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.launch
import java.security.MessageDigest

/**
 * Yalnız JVM test ajanında: [AdminApi]'yi `ws://127.0.0.1:<port>/admin` üzerinden
 * `Authorization: Bearer <token>` ile sunar (Go yönetim kanalının eşi; `hello` gerekmez).
 * Telefonda bu kanal yoktur; orada Flutter platform kanalı kullanılır.
 */
class LocalAdminServer(private val api: AdminApi, private val port: Int, private val token: String) {
    private var server: EmbeddedServer<NettyApplicationEngine, NettyApplicationEngine.Configuration>? = null

    suspend fun start(): Int {
        val s = embeddedServer(Netty, configure = {
            connector {
                host = "127.0.0.1"
                port = this@LocalAdminServer.port
            }
        }) {
            install(WebSockets)
            routing {
                webSocket("/admin") {
                    val auth = call.request.headers["Authorization"].orEmpty()
                    if (!MessageDigest.isEqual(auth.toByteArray(), "Bearer $token".toByteArray())) {
                        call.respond(HttpStatusCode.Unauthorized)
                        return@webSocket
                    }
                    val events = launch { api.events.collect { send(Frame.Text(Codec.encode(it))) } }
                    try {
                        for (frame in incoming) {
                            val text = (frame as? Frame.Text)?.readText() ?: continue
                            val msg = try {
                                Codec.decode(text)
                            } catch (e: ProtocolException) {
                                send(Frame.Text(Codec.encode(ErrorResponse(0, RpcError(e.code, e.message ?: e.code)))))
                                continue
                            }
                            if (msg !is Request) continue
                            val reply = try {
                                Response(msg.id, api.call(msg.method, msg.params))
                            } catch (e: RpcException) {
                                ErrorResponse(msg.id, RpcError(e.code, e.message ?: e.code, e.data))
                            } catch (e: Exception) {
                                ErrorResponse(msg.id, RpcError(ErrorCodes.INTERNAL, "beklenmeyen hata"))
                            }
                            send(Frame.Text(Codec.encode(reply)))
                        }
                    } finally {
                        events.cancel()
                    }
                }
            }
        }
        s.startSuspend(wait = false)
        server = s
        return s.engine.resolvedConnectors().first().port
    }

    suspend fun stop() {
        server?.stopSuspend(0, 1000)
    }
}
