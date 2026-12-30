package io.rcontrol.agent.quick

import io.rcontrol.agent.audio.PinnedTrust
import io.rcontrol.agent.backup.canConnect
import io.rcontrol.agent.protocol.Codec
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.ErrorResponse
import io.rcontrol.agent.protocol.Message
import io.rcontrol.agent.protocol.ProtocolException
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.protocol.Response
import io.rcontrol.agent.server.PROTOCOL_VERSION
import io.rcontrol.agent.store.SealedList
import io.rcontrol.agent.store.Sealer
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.security.SecureRandom
import java.security.cert.CertificateException
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit.MILLISECONDS
import javax.net.ssl.SSLContext
import kotlin.concurrent.thread

/** Ana ekran kısayollarının yönettiği bilgisayar (ADR-0058). */
@Serializable
data class QuickTarget(
    val deviceId: String,
    val name: String,
    val hosts: List<Pair<String, Int>>,
    val fingerprint: String,
    val token: String,
    /** Ağdan ulaşılamayınca denenen eşli bilgisayar (ADR-0042). */
    val bluetoothAddress: String? = null,
    /** Bu telefonun `hello`'daki kimliği. */
    val clientId: String = "",
    val clientName: String = "",
)

/** Seçilen bilgisayarın şifreli kaydı; en çok bir kayıt tutar. */
class QuickStore(file: File, sealer: Sealer) :
    SealedList<QuickTarget>(file, sealer, QuickTarget.serializer(), { it.deviceId }) {
    fun target(): QuickTarget? = list().firstOrNull()

    /** null seçimi kaldırır. */
    @Synchronized
    fun choose(t: QuickTarget?) {
        list().filter { it.deviceId != t?.deviceId }.forEach { remove(it.deviceId) }
        t?.let(::put)
    }

    /** Ad, adres ve kimliği kumandayla eşitler; eşleşmesi silinen bilgisayarın kaydı da silinir. */
    fun sync(paired: List<QuickTarget>) {
        val byId = paired.associateBy { it.deviceId }
        rewrite { t -> byId[t.deviceId]?.copy(clientId = t.clientId, clientName = t.clientName) }
    }
}

enum class QuickAction {
    LOCK,
    MUTE,

    /** Bilgisayarı birine verir; geri almak parola ister, buradan yapılmaz (ADR-0071, 0102). */
    CHILD,
}

/** Bilgisayarın verilebileceği kişi. */
data class QuickPerson(val id: String, val name: String)

enum class QuickResult {
    LOCKED,
    MUTED,
    UNMUTED,
    CHILD,

    /** Bilgisayar zaten başkasında. */
    ALREADY_GIVEN,

    /** Birden çok kişi var: [QuickClient.people] içinden seçilmeli, bir şey değişmedi. */
    CHOOSE,

    /** Ekrandaki hesap başkasına verilecek biçimde kurulmamış. */
    NO_CHILD_MODE,

    /** İstek gitmedi. */
    UNREACHABLE,

    /** İstek gitti, yanıt gelmedi: yapılmış olabilir. */
    NO_ANSWER,
    UNPAIRED,

    /** Bilgisayarın sertifikası eşleştirilenden farklı. */
    WRONG_IDENTITY,

    /** Bilgisayarda açık oturum yok. */
    NO_SESSION,
    FAILED,
}

/**
 * Bağlanır, `hello` der, tek işi yapar ve kapanır. [limitMs] dolunca artık istek göndermez:
 * başarısız denen iş sonradan yapılmaz.
 */
class QuickClient(
    private val target: QuickTarget,
    private val appVersion: String,
    private val limitMs: Long = 8_000,
    private val reachable: (Pair<String, Int>) -> Boolean = ::canConnect,
    /** Bluetooth köprüsünün yerel kapısı; açılamazsa [IOException]. */
    private val tunnel: (String) -> Int = { throw IOException("Bluetooth yok") },
) {
    private var deadline = 0L
    private var sent = false
    private var wrongIdentity = false
    private var kid: String? = null

    /** Sonuç [QuickResult.CHOOSE] ise seçilecek kişiler. */
    var people: List<QuickPerson> = emptyList()
        private set

    private fun left() = ((deadline - System.nanoTime()) / 1_000_000).coerceAtLeast(0)

    /** Bitene dek bekletir; bir kez çağrılır. [kid]: [QuickAction.CHILD] için seçilen kişi. */
    fun run(action: QuickAction, kid: String? = null): QuickResult {
        this.kid = kid
        deadline = System.nanoTime() + limitMs * 1_000_000
        // Adresler birlikte yoklanır: yanıt vermeyen adres ötekilerin süresini yemesin.
        val open = LinkedBlockingQueue<List<Pair<String, Int>>>()
        for (h in target.hosts) {
            thread(name = "quick-probe", isDaemon = true) { open.add(if (reachable(h)) listOf(h) else emptyList()) }
        }
        // Yavaş ad çözümü Bluetooth'un süresini yemesin.
        val spare = if (target.bluetoothAddress == null) 0 else limitMs / 2
        for (i in target.hosts.indices) {
            val found = open.poll((left() - spare).coerceAtLeast(0), MILLISECONDS) ?: break
            for (address in found) attempt(address, action)?.let { return it }
        }
        target.bluetoothAddress?.let { bluetooth(it) }?.let { port -> attempt("127.0.0.1" to port, action) }?.let { return it }
        return if (wrongIdentity) QuickResult.WRONG_IDENTITY else QuickResult.UNREACHABLE
    }

    /** Köprü süresinden geç açılırsa kullanılmaz; bağlanan olmayınca kendisi kapanır. */
    private fun bluetooth(address: String): Int? {
        if (left() == 0L) return null
        val port = LinkedBlockingQueue<Int>()
        thread(name = "quick-bt", isDaemon = true) {
            port.add(
                try {
                    tunnel(address)
                } catch (_: Exception) { // izin o anda geri alınmış ya da adres geçersiz olabilir
                    0
                },
            )
        }
        return port.poll(left(), MILLISECONDS)?.takeIf { it > 0 }
    }

    /** null: istek gitmeden olmadı, sıradaki adres denenebilir. */
    private fun attempt(address: Pair<String, Int>, action: QuickAction): QuickResult? = try {
        Line(address).use { it.perform(action) }
    } catch (e: IOException) {
        if (generateSequence<Throwable>(e) { it.cause }.any { it is CertificateException }) wrongIdentity = true
        if (sent) QuickResult.NO_ANSWER else null
    } catch (_: ProtocolException) {
        if (sent) QuickResult.NO_ANSWER else null
    } catch (_: IllegalArgumentException) { // adres URL'ye çevrilemedi
        null
    }

    /** Ajanın reddettiği istek. */
    private class Refused(val code: String) : Exception(code)

    private inner class Line(address: Pair<String, Int>) : WebSocketListener(), Closeable {
        /** null: bağlantı açıldı. */
        private val inbox = LinkedBlockingQueue<Result<Message?>>()
        private var lastId = 0L
        private val http = PinnedTrust(target.fingerprint).let { trust ->
            val tls = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trust), SecureRandom()) }
            OkHttpClient.Builder()
                .sslSocketFactory(tls.socketFactory, trust)
                .hostnameVerifier { _, _ -> true } // kimlik parmak iziyle doğrulanır
                .connectTimeout(limitMs, MILLISECONDS)
                .readTimeout(limitMs, MILLISECONDS)
                .followRedirects(false)
                .build()
        }
        private val ws = http.newWebSocket(
            okhttp3.Request.Builder().url(
                HttpUrl.Builder().scheme("https").host(address.first).port(address.second).addPathSegment("ws").build(),
            ).build(),
            this,
        )

        override fun onOpen(webSocket: WebSocket, response: okhttp3.Response) {
            inbox.add(Result.success(null))
        }

        override fun onMessage(webSocket: WebSocket, text: String) {
            inbox.add(runCatching { Codec.decode(text) })
        }

        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
            webSocket.close(1000, null)
            inbox.add(Result.failure(IOException("bağlantı kapandı")))
        }

        override fun onFailure(webSocket: WebSocket, t: Throwable, response: okhttp3.Response?) {
            inbox.add(Result.failure(t as? IOException ?: IOException(t)))
        }

        private fun next(): Message? = (inbox.poll(left(), MILLISECONDS) ?: throw IOException("süre doldu")).getOrThrow()

        /** [acts]: istek bilgisayarda bir şey değiştirir. */
        private fun call(method: String, params: Map<String, JsonPrimitive> = emptyMap(), acts: Boolean = false): JsonObject {
            val id = ++lastId
            if (left() == 0L || !ws.send(Codec.encode(Request(id, method, JsonObject(params))))) throw IOException("gönderilemedi")
            if (acts) sent = true
            while (true) {
                val m = next()
                if (m is Response && m.id == id) return m.result as? JsonObject ?: JsonObject(emptyMap())
                if (m is ErrorResponse && m.id == id) throw Refused(m.error.code)
            }
        }

        fun perform(action: QuickAction): QuickResult = try {
            next() // bağlantı açılsın
            val hello = call(
                "hello",
                mapOf(
                    "protocolVersion" to JsonPrimitive(PROTOCOL_VERSION),
                    "deviceId" to JsonPrimitive(target.clientId),
                    "deviceName" to JsonPrimitive(target.clientName),
                    "platform" to JsonPrimitive("android"),
                    "appVersion" to JsonPrimitive(appVersion),
                    "token" to JsonPrimitive(target.token),
                ),
            )
            if (!hello.flag("paired")) QuickResult.UNPAIRED else act(action)
        } catch (e: Refused) {
            when (e.code) {
                ErrorCodes.UNAVAILABLE -> if (action == QuickAction.CHILD) QuickResult.NO_CHILD_MODE else QuickResult.NO_SESSION
                ErrorCodes.UNAUTHORIZED -> QuickResult.UNPAIRED
                else -> QuickResult.FAILED
            }
        }

        private fun act(action: QuickAction): QuickResult = when (action) {
            QuickAction.LOCK -> {
                call("power.lock", acts = true)
                QuickResult.LOCKED
            }
            QuickAction.MUTE -> {
                val mute = !call("audio.get").flag("muted")
                call("audio.mute", mapOf("muted" to JsonPrimitive(mute)), acts = true)
                if (mute) QuickResult.MUTED else QuickResult.UNMUTED
            }
            QuickAction.CHILD -> give()
        }

        private fun give(): QuickResult {
            val accounts = (call("balance.get")["accounts"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
            // Ekranda birden çok hesap olabilir: kurulu olan ajanın da seçeceği hesaptır.
            when (accounts.firstOrNull { it.flag("current") && it.flag("shared") && it.text("child") != "always" }?.text("child")) {
                "on" -> return QuickResult.ALREADY_GIVEN
                "off" -> Unit
                else -> return QuickResult.NO_CHILD_MODE
            }
            val all = accounts.filter { it.flag("kid") }
                .mapNotNull { a -> a.text("sid")?.let { QuickPerson(it, a.text("name").orEmpty()) } }
            if (kid == null && all.size > 1) {
                people = all
                return QuickResult.CHOOSE
            }
            val who = kid ?: all.singleOrNull()?.id
            call("balance.childOn", if (who == null) emptyMap() else mapOf("profile" to JsonPrimitive(who)), acts = true)
            return QuickResult.CHILD
        }

        private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull

        private fun JsonObject.flag(key: String) = (get(key) as? JsonPrimitive)?.booleanOrNull == true

        override fun close() {
            if (left() == 0L) ws.cancel() else ws.close(1000, null)
            http.dispatcher.executorService.shutdown()
        }
    }
}
