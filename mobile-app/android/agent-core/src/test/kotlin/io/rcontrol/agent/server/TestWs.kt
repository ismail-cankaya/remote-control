package io.rcontrol.agent.server

import io.rcontrol.agent.protocol.Codec
import io.rcontrol.agent.protocol.Message
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import java.security.MessageDigest
import java.security.cert.X509Certificate
import java.util.concurrent.CompletableFuture
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

/** Parmak izini sabitleyen OkHttp istemcisi (kumandanın davranışı). */
fun pinnedClient(fingerprint: ByteArray): OkHttpClient {
    val tm = object : X509TrustManager {
        override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = Unit
        override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {
            val fp = MessageDigest.getInstance("SHA-256").digest(chain[0].encoded)
            if (!fp.contentEquals(fingerprint)) throw java.security.cert.CertificateException("parmak izi uyuşmuyor")
        }
        override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
    }
    val ctx = SSLContext.getInstance("TLS").apply { init(null, arrayOf(tm), null) }
    return OkHttpClient.Builder()
        .sslSocketFactory(ctx.socketFactory, tm)
        .hostnameVerifier { _, _ -> true }
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .build()
}

/** Test WebSocket'i: gelen metinleri kuyruğa alır, kapanışı bildirir. */
class TestWs(val client: OkHttpClient, val url: String) {
    val messages = LinkedBlockingQueue<String>()
    val closed = CompletableFuture<Int>()
    val ws: WebSocket = client.newWebSocket(Request.Builder().url(url).build(), object : WebSocketListener() {
        override fun onMessage(webSocket: WebSocket, text: String) {
            messages.add(text)
        }
        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
            webSocket.close(1000, null)
            closed.complete(code)
        }
        override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
            closed.complete(code)
        }
        override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
            closed.complete(-1)
        }
    })

    private var nextId = 1L

    fun send(raw: String) = check(ws.send(raw)) { "gönderilemedi" }

    fun call(method: String, params: String = "{}"): Long {
        val id = nextId++
        send("""{"id":$id,"method":"$method","params":$params}""")
        return id
    }

    fun next(timeoutMs: Long = 5000): Message =
        Codec.decode(messages.poll(timeoutMs, TimeUnit.MILLISECONDS) ?: error("mesaj gelmedi"))

    fun nextObject(timeoutMs: Long = 5000): JsonObject =
        Json.parseToJsonElement(messages.poll(timeoutMs, TimeUnit.MILLISECONDS) ?: error("mesaj gelmedi")).jsonObject

    fun hello(version: Int = 1, token: String? = null): Message {
        val tok = token?.let { ""","token":"$it"""" } ?: ""
        call("hello", """{"protocolVersion":$version,"deviceId":"c1","deviceName":"Test","platform":"windows","appVersion":"0.1.0"$tok}""")
        return next()
    }

    /** İstemci tarafından kapatır. */
    fun closeClient() {
        ws.close(1000, null)
    }

    fun awaitClosed(timeoutMs: Long = 5000): Int = closed.get(timeoutMs, TimeUnit.MILLISECONDS)
}

/**
 * Ham TLS soketiyle WebSocket: el sıkışır, bir metin çerçevesi gönderir, sonra hiçbir şeye
 * yanıt vermez (ping'e pong yok, FIN yok) — kapağı kapanan dizüstü / sessizce düşen Wi-Fi.
 */
class SilentWs(fingerprint: ByteArray, port: Int) : AutoCloseable {
    private val socket: javax.net.ssl.SSLSocket

    init {
        val tm = object : X509TrustManager {
            override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = Unit
            override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {
                val fp = MessageDigest.getInstance("SHA-256").digest(chain[0].encoded)
                if (!fp.contentEquals(fingerprint)) throw java.security.cert.CertificateException("parmak izi")
            }
            override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
        }
        val ctx = SSLContext.getInstance("TLS").apply { init(null, arrayOf(tm), null) }
        socket = ctx.socketFactory.createSocket("127.0.0.1", port) as javax.net.ssl.SSLSocket
        val out = socket.outputStream
        out.write(
            ("GET /ws HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
                "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n").toByteArray(),
        )
        out.flush()
        // Yanıt başlıklarını sonuna kadar oku.
        val inp = socket.inputStream
        var tail = 0
        while (tail != 0x0d0a0d0a) {
            val b = inp.read()
            check(b >= 0) { "el sıkışma kesildi" }
            tail = (tail shl 8) or b
        }
    }

    /** Maskeli tek metin çerçevesi (≤ 65535 bayt). */
    fun sendText(text: String) {
        val payload = text.toByteArray()
        val mask = byteArrayOf(1, 2, 3, 4)
        val head = java.io.ByteArrayOutputStream()
        head.write(0x81)
        if (payload.size < 126) {
            head.write(0x80 or payload.size)
        } else {
            head.write(0x80 or 126)
            head.write(payload.size shr 8)
            head.write(payload.size and 0xff)
        }
        head.write(mask)
        payload.forEachIndexed { i, b -> head.write(b.toInt() xor mask[i % 4].toInt()) }
        socket.outputStream.write(head.toByteArray())
        socket.outputStream.flush()
    }

    fun hello(token: String) = sendText(
        """{"id":1,"method":"hello","params":{"protocolVersion":1,"deviceId":"c1","deviceName":"Test","platform":"windows","appVersion":"0.1.0","token":"$token"}}""",
    )

    /** Ajan bağlantıyı kesene kadar okur, gelene yanıt vermez. */
    fun awaitEnd(): Boolean {
        val buf = ByteArray(1024)
        return runCatching { while (socket.inputStream.read(buf) >= 0) Unit }.let { true }
    }

    override fun close() = socket.close()
}
