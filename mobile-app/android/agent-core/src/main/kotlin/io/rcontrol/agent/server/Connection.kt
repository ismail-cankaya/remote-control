package io.rcontrol.agent.server

import io.rcontrol.agent.transfer.ActivityTracker

import io.rcontrol.agent.protocol.Codec
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.ErrorResponse
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.protocol.Message
import io.rcontrol.agent.protocol.ProtocolException
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.protocol.Response
import io.rcontrol.agent.protocol.RpcError
import kotlinx.serialization.json.JsonElement
import java.time.Instant

/** Yöntem hatası; [closeAfter] ise yanıttan sonra bağlantı kapatılır. */
class RpcException(
    val code: String,
    message: String,
    val data: JsonElement? = null,
    val closeAfter: Boolean = false,
) : Exception(message)

/** Eşleşmiş çağrıları işleyen yönlendirici; hata durumunda [RpcException] fırlatır. */
fun interface Router {
    suspend fun handle(conn: ConnectionContext, req: Request): JsonElement
}

/**
 * Tek bir kumanda bağlantısı. [clientId] eşleşmiş bağlantıda doludur (hello token'ı veya
 * başarılı eşleştirme ile). [send] eşzamanlı çağrılabilir.
 */
class ConnectionContext internal constructor(
    private val sender: suspend (Message) -> Unit,
    private val closer: suspend (String) -> Unit,
    /** Bluetooth'tan gelen bağlantı: bazı özellikler kapalıdır (ADR-0042). */
    val bluetooth: Boolean = false,
) {
    @Volatile
    var clientId: String? = null
        private set

    /** Eşleştirmesi kaldırıldı: bağlantı kapanana dek hiçbir isteği çalışmaz. */
    @Volatile
    internal var revoked = false

    val paired: Boolean get() = clientId != null && !revoked

    private val closeHandlers = ArrayList<() -> Unit>()

    /** Doluysa kumanda misafirdir: o ana dek yalnız ekranı izler (ADR-0097). */
    @Volatile
    var guestUntil: Instant? = null
        private set

    val guest: Boolean get() = guestUntil != null

    /** Her eşleşmede çağrılır; [guestUntil] değişmiş olabilir (AgentServer). */
    internal var onIdentity: ((ConnectionContext) -> Unit)? = null

    /** Eşleşince bir kez çağrılır (AgentServer: [holdWhileOpen] ile uyanık tutma). */
    internal var onPaired: ((ConnectionContext) -> Unit)? = null

    /** Süren isteklerini iptal eder (AgentServer). */
    internal var cancelJobs: () -> Unit = {}

    /** Bağlantıyı karşı tarafı beklemeden keser (AgentServer). */
    internal var abort: () -> Unit = {}

    fun markPaired(clientId: String, guestUntil: Instant? = null) {
        val first = this.clientId == null
        this.guestUntil = guestUntil // önce sınır: arada yetkili görünmesin
        this.clientId = clientId
        if (first) onPaired?.invoke(this)
        onIdentity?.invoke(this)
    }

    /** Misafire yalnız [GUEST_EVENTS] gider. */
    suspend fun send(m: Message) {
        if (guest && m is Event && m.event !in GUEST_EVENTS) return
        sender(m)
    }

    suspend fun close(reason: String) = closer(reason)

    private var closed = false

    /** Bağlantı kapanınca bir kez çağrılır (ör. SAS akışını bitirmek için); kapanmışsa hemen. */
    fun invokeOnClose(f: () -> Unit) {
        val now = synchronized(closeHandlers) {
            if (!closed) closeHandlers += f
            closed
        }
        if (now) f()
    }

    internal fun fireClosed() {
        val handlers = synchronized(closeHandlers) {
            closed = true
            closeHandlers.toList().also { closeHandlers.clear() }
        }
        handlers.forEach { runCatching(it) }
    }

    /** [holdWhileOpen] tutuşu (bağlantı başına en fazla bir). */
    internal var held: AutoCloseable? = null
}

/**
 * Bağlantı açık kaldıkça [activity]'den bir tutuş alır (eşleşmiş bağlı kumanda cihazı uyanık
 * tutar); bağlantı kapanınca bırakılır. İkinci çağrı etkisizdir.
 */
fun ConnectionContext.holdWhileOpen(activity: ActivityTracker) {
    synchronized(this) {
        if (held != null) return
        val h = activity.begin()
        held = h
        invokeOnClose { h.close() }
    }
}

internal suspend fun ConnectionContext.sendError(id: Long, e: RpcException) =
    send(ErrorResponse(id, RpcError(e.code, e.message ?: e.code, e.data)))

internal suspend fun ConnectionContext.sendResult(id: Long, result: JsonElement) = send(Response(id, result))

/** Gelen metin çerçevesini çözer; çözülemezse `invalid_message`. */
internal fun decodeFrame(text: String?): Message =
    try {
        Codec.decode(text ?: throw ProtocolException(ErrorCodes.INVALID_MESSAGE, "metin çerçevesi değil"))
    } catch (e: ProtocolException) {
        throw RpcException(ErrorCodes.INVALID_MESSAGE, e.message ?: "geçersiz mesaj")
    }
