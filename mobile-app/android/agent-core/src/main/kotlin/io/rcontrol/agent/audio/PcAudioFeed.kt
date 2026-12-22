package io.rcontrol.agent.audio

import java.io.Closeable
import java.io.IOException
import java.io.InputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket
import javax.net.ssl.X509TrustManager

/** Bilgisayarın ses akışının adresi ve kimliği (protocol/README.md §12). */
data class PcAudioTarget(
    val host: String,
    val port: Int,
    /** Ajanın sertifika parmak izi: SHA-256(DER), küçük harf hex. */
    val fingerprint: String,
    val token: String,
    val lowQuality: Boolean = false,
)

data class PcmFormat(val sampleRate: Int, val channels: Int) {
    val bytesPerMs: Int get() = sampleRate * channels * 2 / 1000
    val frameBytes: Int get() = channels * 2

    companion object {
        /** `s16le;rate=48000;channels=2`; tanınmazsa null. */
        fun parse(header: String?): PcmFormat? {
            val parts = header?.split(';')?.map { it.trim() } ?: return null
            if (parts.firstOrNull() != "s16le") return null
            fun value(key: String) = parts.firstOrNull { it.startsWith("$key=") }?.substringAfter('=')?.toIntOrNull()
            val rate = value("rate") ?: return null
            val channels = value("channels") ?: return null
            return if (rate in 8000..96000 && channels in 1..2) PcmFormat(rate, channels) else null
        }
    }
}

/** Ajan akışı vermedi; [status] HTTP durumu (404: ajan ses akışını tanımıyor). */
class PcAudioRefused(val status: Int) : IOException("HTTP $status")

/**
 * Bilgisayarın sesini HTTP/1.0 ile (parçalama yok: gövde bağlantı kapanana dek akar) okuyan
 * bağlantı. Sertifika parmak izine sabitlidir; token yalnız parmak izi tuttuktan sonra gönderilir.
 */
class PcAudioFeed private constructor(
    private val socket: Socket,
    private val input: InputStream,
    val format: PcmFormat,
) : Closeable {
    /** Okunan bayt sayısı; akış bittiyse -1. Ajan sessizlikte de saniyede bir veri gönderir. */
    fun read(buf: ByteArray): Int = input.read(buf)

    override fun close() = socket.close()

    companion object {
        private const val CONNECT_MS = 8_000

        /** PC'deki izin sorusu 60 saniye bekler. */
        private const val ANSWER_MS = 70_000
        private const val READ_MS = 6_000
        private const val MAX_HEADER = 16 * 1024

        /**
         * Bağlanır ve başlıkları okur. [onSocket], bekleyen bağlantının dışarıdan kapatılabilmesi
         * için soketi hemen verir.
         */
        fun open(target: PcAudioTarget, onSocket: (Socket) -> Unit = {}): PcAudioFeed {
            val raw = Socket()
            onSocket(raw)
            try {
                raw.connect(InetSocketAddress(target.host, target.port), CONNECT_MS)
                raw.soTimeout = CONNECT_MS
                raw.tcpNoDelay = true
                val ctx = SSLContext.getInstance("TLS")
                ctx.init(null, arrayOf(PinnedTrust(target.fingerprint)), SecureRandom())
                val tls = ctx.socketFactory.createSocket(raw, target.host, target.port, true) as SSLSocket
                tls.startHandshake()
                tls.soTimeout = ANSWER_MS
                val quality = if (target.lowQuality) "low" else "high"
                val request = "GET /audio/stream?quality=$quality HTTP/1.0\r\n" +
                    "Host: rcontrol\r\nAuthorization: Bearer ${target.token}\r\n\r\n"
                tls.outputStream.apply { write(request.toByteArray(Charsets.US_ASCII)); flush() }
                val input = tls.inputStream.buffered(16 * 1024)
                val (status, headers) = readHead(input)
                if (status != 200) throw PcAudioRefused(status)
                val format = PcmFormat.parse(headers["audio-format"]) ?: throw IOException("Audio-Format tanınmadı")
                tls.soTimeout = READ_MS
                return PcAudioFeed(tls, input, format)
            } catch (e: Throwable) {
                runCatching { raw.close() }
                throw e
            }
        }

        private fun readHead(input: InputStream): Pair<Int, Map<String, String>> {
            val sb = StringBuilder()
            while (!sb.endsWith("\r\n\r\n")) {
                val b = input.read()
                if (b < 0) throw IOException("Yanıt yarım kaldı")
                sb.append(b.toChar())
                if (sb.length > MAX_HEADER) throw IOException("Yanıt başlığı çok uzun")
            }
            val lines = sb.split("\r\n")
            val status = lines.first().split(' ').getOrNull(1)?.toIntOrNull() ?: throw IOException("HTTP yanıtı değil")
            val headers = lines.drop(1).filter { ':' in it }
                .associate { it.substringBefore(':').trim().lowercase() to it.substringAfter(':').trim() }
            return status to headers
        }
    }
}

internal class PinnedTrust(private val fingerprint: String) : X509TrustManager {
    override fun checkClientTrusted(chain: Array<out X509Certificate>?, authType: String?) =
        throw CertificateException("İstemci sertifikası beklenmez")

    override fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?) {
        val der = chain?.firstOrNull()?.encoded ?: throw CertificateException("Sertifika yok")
        val seen = MessageDigest.getInstance("SHA-256").digest(der).joinToString("") { "%02x".format(it) }
        if (seen != fingerprint) throw CertificateException("Parmak izi tutmuyor")
    }

    override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
}
