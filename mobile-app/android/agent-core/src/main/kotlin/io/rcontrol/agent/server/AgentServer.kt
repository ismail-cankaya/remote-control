package io.rcontrol.agent.server

import io.rcontrol.agent.transfer.ActivityTracker
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.application.ApplicationCallPipeline
import io.ktor.server.application.call
import io.ktor.server.application.install
import io.ktor.server.engine.EmbeddedServer
import io.ktor.server.engine.connector
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.netty.NettyApplicationEngine
import io.ktor.server.request.path
import io.ktor.server.response.respond
import io.ktor.server.routing.routing
import io.ktor.server.websocket.DefaultWebSocketServerSession
import io.ktor.server.websocket.WebSockets
import io.ktor.server.websocket.webSocket
import io.ktor.websocket.CloseReason
import io.ktor.websocket.Frame
import io.ktor.websocket.close
import io.ktor.websocket.readText
import io.netty.channel.ChannelOption
import io.netty.handler.ssl.SslHandler
import io.rcontrol.agent.identity.KeyMaterial
import io.rcontrol.agent.protocol.Codec
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.MAX_MESSAGE_BYTES
import io.rcontrol.agent.protocol.Request
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.ClosedReceiveChannelException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.ConcurrentHashMap
import javax.net.ssl.SSLContext
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

data class ServerConfig(
    val host: String,
    val port: Int = 47800,
    val helloTimeout: Duration = 10.seconds,
    /** Ping aralığı; bu sürede pong gelmezse bağlantı kapanır (sessiz kopuşta CPU kilidi bırakılır). */
    val pingPeriod: Duration = 15.seconds,
    /** Bluetooth dinleyicisinin bağlandığı, yalnız 127.0.0.1'deki ikinci kapı açılsın mı (ADR-0042). */
    val bluetooth: Boolean = false,
)

/** Bluetooth'ta tek mesaj sınırı (ADR-0042 §7). */
const val MAX_BLUETOOTH_MESSAGE_BYTES = 256 shl 10

/** Ek HTTP uç noktaları (ör. `/files/…` aktarımı). */
fun interface HttpRoutes {
    fun install(route: io.ktor.server.routing.Route)
}

/**
 * Ajanın TLS sunucusu (ADR-0024): `/ws` kontrol kanalı ve isteğe bağlı `/files`, tek dinleyicide.
 * TLS, [KeyMaterial]'ın anahtar yöneticileriyle Netty hattının başına eklenir; böylece Android
 * Keystore'daki dışa aktarılamayan anahtar da kullanılabilir.
 */
class AgentServer(
    private val cfg: ServerConfig,
    private val key: KeyMaterial,
    private val hello: HelloHandler,
    private val router: Router,
    private val files: HttpRoutes?,
    /** Eşleşmiş bağlantılar açık kaldıkça tutulur (Android: CPU kilidi); null → yok. */
    private val activity: ActivityTracker? = null,
    /** Misafirin süresi doldu: kaydı silinir, yayını biter; ardından bağlantısı kapanır. */
    private val guestExpired: suspend (ConnectionContext) -> Unit = {},
) {
    private var server: EmbeddedServer<NettyApplicationEngine, NettyApplicationEngine.Configuration>? = null
    /** Bluetooth kapısı ([start] sonrası); kapalıysa 0. */
    @Volatile
    var bluetoothPort = 0
        private set

    private val conns = ConcurrentHashMap.newKeySet<ConnectionContext>()

    /** Açık bağlantılar (olay yayını ve iptal için). */
    val connections: Collection<ConnectionContext> get() = conns.toList()

    private val paired = MutableStateFlow(0)

    /** Eşleşmiş açık bağlantı sayısı (Android bildirimi: "N bağlı cihaz"). */
    val pairedCount: StateFlow<Int> = paired.asStateFlow()

    private fun recount() {
        paired.value = conns.count { it.paired }
    }

    private val scope = CoroutineScope(SupervisorJob() + kotlinx.coroutines.Dispatchers.IO)

    /** Misafirin süresini bağlantıya bağlar; tam eşleşmede eski sınır kalkar. */
    private fun limitGuest(c: ConnectionContext) {
        guestJobs.remove(c)?.cancel()
        val until = c.guestUntil ?: return
        guestJobs[c] = scope.launch {
            delay(java.time.Duration.between(java.time.Instant.now(), until).toMillis())
            c.revoked = true
            runCatching { guestExpired(c) }
            closeRevoked(c)
        }
    }

    private val guestJobs = ConcurrentHashMap<ConnectionContext, Job>()

    /**
     * [clientId] kumandasının bağlantılarını hemen yetkisiz kılar, süren isteklerini iptal eder ve kapatır
     * (eşleştirme iptali). Kapanışı yanıtlamayan kumanda [REVOKED_GRACE] sonunda kesilir.
     */
    fun closeClient(clientId: String) {
        val revoked = conns.filter { it.clientId == clientId }
        revoked.forEach { it.revoked = true }
        revoked.forEach(::closeRevoked)
        recount()
    }

    private fun closeRevoked(c: ConnectionContext) {
        c.cancelJobs()
        c.fireClosed() // yayın ve abonelikler kapanışı beklemesin
        scope.launch {
            withTimeoutOrNull(REVOKED_GRACE) { runCatching { c.close("eşleştirme iptal edildi") } }
            delay(REVOKED_GRACE)
            c.abort()
        }
        recount()
    }

    /** Sunucuyu başlatır ve dinlenen portu döner ([ServerConfig.port] 0 ise rastgele). */
    suspend fun start(): Int {
        val ssl = SSLContext.getInstance("TLS").apply { init(key.keyManagers, null, null) }
        val s = embeddedServer(Netty, configure = {
            connector {
                host = cfg.host
                port = cfg.port
            }
            if (cfg.bluetooth) {
                connector {
                    host = "127.0.0.1"
                    port = 0
                }
            }
            enableHttp2 = false
            if (!System.getProperty("os.name").orEmpty().startsWith("Windows")) {
                // Yeniden başlatmada TIME_WAIT yüzünden "port meşgul" olmasın (Windows'ta bu seçenek
                // portun başka süreçle paylaşılmasına izin verdiği için kullanılmaz).
                configureBootstrap = { option(ChannelOption.SO_REUSEADDR, true) }
            }
            channelPipelineConfig = {
                addFirst("ssl", SslHandler(ssl.createSSLEngine().apply { useClientMode = false }))
            }
        }) {
            install(WebSockets) {
                maxFrameSize = MAX_MESSAGE_BYTES.toLong()
                // Sessizce kopan kumanda (kapak kapandı, Wi-Fi düştü) FIN göndermez: pong gelmezse kapat.
                pingPeriodMillis = cfg.pingPeriod.inWholeMilliseconds
                timeoutMillis = cfg.pingPeriod.inWholeMilliseconds
            }
            // Bluetooth kapısından yalnız kontrol kanalı ve uyarılar geçer.
            intercept(ApplicationCallPipeline.Plugins) {
                if (isBluetooth(call) && call.request.path() !in setOf("/ws", "/alerts")) {
                    call.respond(HttpStatusCode.Forbidden)
                    finish()
                }
            }
            routing {
                webSocket("/ws") { serve(this) }
                files?.install(this)
            }
        }
        // Bağlamadan önce kaydedilir: başlatma yarıda iptal edilirse stop() yine kapatır.
        server = s
        s.startSuspend(wait = false)
        val ports = s.engine.resolvedConnectors().map { it.port }
        if (cfg.bluetooth) bluetoothPort = ports[1]
        return ports.first()
    }

    private fun isBluetooth(call: ApplicationCall) =
        bluetoothPort != 0 && call.request.local.localPort == bluetoothPort

    suspend fun stop() {
        val s = server ?: return
        server = null
        conns.forEach { runCatching { it.close("sunucu durduruluyor") } }
        s.stopSuspend(gracePeriodMillis = 0, timeoutMillis = 1000)
    }

    private suspend fun serve(session: DefaultWebSocketServerSession) {
        val jobs = CoroutineScope(session.coroutineContext + SupervisorJob(session.coroutineContext[kotlinx.coroutines.Job]))
        val ctx = ConnectionContext(
            sender = { m -> session.send(Frame.Text(Codec.encode(m))) },
            closer = { r -> session.close(CloseReason(CloseReason.Codes.VIOLATED_POLICY, r)) },
            bluetooth = isBluetooth(session.call),
        )
        ctx.onPaired = { c ->
            activity?.let(c::holdWhileOpen)
            recount()
        }
        ctx.onIdentity = ::limitGuest
        ctx.cancelJobs = { jobs.cancel() }
        ctx.abort = { session.cancel() }
        conns += ctx
        val sem = Semaphore(MAX_CONCURRENT)
        var helloDone = false
        try {
            while (true) {
                val frame = if (helloDone) {
                    session.incoming.receive()
                } else {
                    withTimeoutOrNull(cfg.helloTimeout) { session.incoming.receive() } ?: break
                }
                if (ctx.revoked) break
                if (ctx.bluetooth && frame.data.size > MAX_BLUETOOTH_MESSAGE_BYTES) break
                val text = (frame as? Frame.Text)?.readText()
                val msg = try {
                    decodeFrame(text)
                } catch (e: RpcException) {
                    ctx.sendError(0, e)
                    if (!helloDone) break else continue
                }
                if (msg !is Request) {
                    if (!helloDone) break else continue // kumandadan yanıt/olay beklenmez
                }
                if (msg.method == "hello") {
                    if (helloDone) {
                        ctx.sendError(msg.id, RpcException(ErrorCodes.INVALID_PARAMS, "hello zaten yapıldı"))
                        continue
                    }
                    try {
                        val r = hello.handle(msg.params)
                        r.client?.let { ctx.markPaired(it.id, it.guestUntil) }
                        // Eşleştirme tam bu arada kaldırıldıysa closeClient bu bağlantıyı görmemiş olabilir.
                        if (r.client != null && hello.handle(msg.params).client == null) {
                            ctx.revoked = true
                            throw RpcException(ErrorCodes.UNAUTHORIZED, "eşleştirme iptal edildi", closeAfter = true)
                        }
                        helloDone = true
                        ctx.sendResult(msg.id, r.response)
                    } catch (e: RpcException) {
                        ctx.sendError(msg.id, e)
                        if (e.closeAfter) break
                    }
                    continue
                }
                if (!helloDone) {
                    ctx.sendError(msg.id, RpcException(ErrorCodes.INVALID_MESSAGE, "ilk mesaj hello olmalı"))
                    break
                }
                if (!ctx.paired && !msg.method.startsWith("pairing.")) {
                    ctx.sendError(msg.id, RpcException(ErrorCodes.UNAUTHORIZED, "bu cihaz eşleşmemiş"))
                    continue
                }
                if (ctx.guest && msg.method !in GUEST_METHODS && !msg.method.startsWith("pairing.")) {
                    ctx.sendError(msg.id, guestDenied())
                    continue
                }
                jobs.launch { sem.withPermit { dispatch(ctx, msg) } }
            }
            session.close(CloseReason(CloseReason.Codes.VIOLATED_POLICY, "protokol ihlali"))
        } catch (_: ClosedReceiveChannelException) {
            // kumanda kapattı veya 1 MiB sınırı aşıldı
        } finally {
            conns -= ctx
            guestJobs.remove(ctx)?.cancel()
            recount()
            jobs.cancel()
            ctx.fireClosed()
        }
    }

    private suspend fun dispatch(ctx: ConnectionContext, req: Request) {
        try {
            if (ctx.bluetooth && closedOnBluetooth(req.method)) {
                throw RpcException(ErrorCodes.TRANSPORT_UNSUPPORTED, "Bu özellik Bluetooth bağlantısında kullanılamaz; Wi-Fi gerekir")
            }
            val result = router.handle(ctx, req)
            if (ctx.bluetooth && result.toString().encodeToByteArray().size > MAX_BLUETOOTH_MESSAGE_BYTES - 1024) {
                throw RpcException(ErrorCodes.TOO_LARGE, "Yanıt Bluetooth için çok büyük; Wi-Fi gerekir")
            }
            ctx.sendResult(req.id, result)
        } catch (e: CancellationException) {
            throw e
        } catch (e: RpcException) {
            ctx.sendError(req.id, e)
            if (e.closeAfter) ctx.close("protokol ihlali")
        } catch (e: Exception) {
            ctx.sendError(req.id, RpcException(ErrorCodes.INTERNAL, "beklenmeyen hata"))
        }
    }

    private companion object {
        /** Bir bağlantının eşzamanlı işlenen isteği. */
        const val MAX_CONCURRENT = 8

        /** Eşleştirmesi kaldırılan kumandanın kapanışı yanıtlaması için süre. */
        val REVOKED_GRACE = 1.seconds

        fun closedOnBluetooth(m: String) = m.startsWith("fs.") || m.startsWith("screen.") ||
            m.startsWith("camera.") || m == "clipboard.setImage"
    }
}
