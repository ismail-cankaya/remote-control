package io.rcontrol.agent.pairing

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Duration
import java.time.Instant
import java.util.Base64
import kotlin.time.Duration.Companion.seconds

/**
 * Eşleşen kumanda. [guest] doluysa erişim o kadar sürer (ADR-0097); kodu açan belirler, kumandanın
 * gönderdiği değer kullanılmaz.
 */
data class PairingClient(val id: String, val name: String, val platform: String, val guest: Duration? = null)

/** `admin.pairing.start` teklifi: kod yalnız SAS yolu, QR sırrı yalnız QR yolu içindir. */
data class PairingOffer(val code: String, val qrSecret: String, val expiresAt: Instant)

/** Yönetim kanalına giden eşleştirme olayları (protocol/README.md §5.3). */
sealed interface AdminEvent {
    data class SasPending(val sas: String, val client: PairingClient) : AdminEvent
    data class Completed(val client: PairingClient) : AdminEvent
    data class Failed(val reason: String) : AdminEvent
}

/**
 * Tek eşleştirme oturumu (Go `pairing.Manager` karşılığı): 6 haneli kod, 32 baytlık QR sırrı,
 * 5 dk geçerlilik, oturuma ait 5 hatalı deneme, aynı anda tek SAS akışı. Hatalar doğrudan
 * protokol koduyla [RpcException] olarak fırlar (§5.1 tablosu).
 */
class PairingSession(
    private val fingerprint: ByteArray,
    private val now: () -> Instant,
    private val random: SecureRandom,
) {
    internal enum class State { IDLE, COMMITTED, REVEALED, CONFIRMING }

    internal class Dead(val code: String, val message: String)

    internal inner class Session(val offer: PairingOffer, val guest: Duration?) {
        var failures = 0
        var dead: Dead? = null
        var state = State.IDLE
        var client: PairingClient? = null
        var na: ByteArray = ByteArray(0)
        val decision = Channel<Boolean>(1) // karar onaydan önce gelebilir
        val done = Job()
    }

    private val lock = Any()
    private var sess: Session? = null
    private val _events = MutableSharedFlow<AdminEvent>(extraBufferCapacity = 64)
    val events: SharedFlow<AdminEvent> = _events

    /** [guest] doluysa misafir kodu, değilse tam eşleştirme. */
    fun start(guest: Duration? = null): PairingOffer {
        val secret = ByteArray(32).also(random::nextBytes)
        val offer = PairingOffer(
            code = "%06d".format(random.nextInt(1_000_000)),
            qrSecret = b64(secret),
            expiresAt = now().plus(TTL),
        )
        synchronized(lock) {
            sess?.takeIf { it.dead == null }?.let { old ->
                // Boşta duran eski teklif sessizce biter; süren SAS akışı "cancelled" alır.
                kill(old, NO_SESSION, if (old.state != State.IDLE) "cancelled" else null)
            }
            sess = Session(offer, guest)
        }
        return offer
    }

    fun cancel() = synchronized(lock) {
        sess?.takeIf { it.dead == null }?.let { kill(it, NO_SESSION, "cancelled") }
        Unit
    }

    /** QR yolu: yalnız QR sırrını kabul eder; dönen kumandada misafir süresi yazar. */
    fun claim(secret: String, client: PairingClient): PairingClient = synchronized(lock) {
        val s = live()
        if (s.state != State.IDLE) throw err(BUSY)
        checkSecret(s, secret, s.offer.qrSecret)
        val c = client.copy(guest = s.guest)
        s.client = c
        kill(s, NO_SESSION, null)
        _events.tryEmit(AdminEvent.Completed(c))
        c
    }

    /** SAS yolu: yalnız 6 haneli kodu kabul eder; akış ve taahhüt döner. */
    fun begin(code: String, client: PairingClient): Pair<PairingFlow, ByteArray> = synchronized(lock) {
        val s = live()
        if (s.state != State.IDLE) throw err(BUSY)
        checkSecret(s, code, s.offer.code)
        s.na = ByteArray(32).also(random::nextBytes)
        s.state = State.COMMITTED
        s.client = client.copy(guest = s.guest)
        PairingFlow(s) to Sas.commitment(s.na)
    }

    /** PC'deki kullanıcının SAS kararı. */
    fun decide(approve: Boolean) = synchronized(lock) {
        val s = sess
        if (s == null || s.dead != null || (s.state != State.REVEALED && s.state != State.CONFIRMING)) throw err(BAD_STATE)
        if (!s.decision.trySend(approve).isSuccess) throw err(BAD_STATE) // karar zaten verildi
    }

    /** Bir bağlantının SAS akışı. */
    inner class PairingFlow internal constructor(private val s: Session) {
        private fun current() {
            if (sess !== s) throw err(NO_SESSION)
            s.dead?.let { throw RpcException(it.code, it.message) }
        }

        /** Kumandanın `Nc`'sini alır, `Na`'yı açıklar ve SAS'ı yönetim kanalına bildirir. */
        fun reveal(nc: ByteArray): ByteArray = synchronized(lock) {
            current()
            if (s.state != State.COMMITTED || nc.size != 32) throw err(BAD_STATE)
            val client = s.client!!
            val sas = Sas.code(s.na, nc, fingerprint, client.id)
            s.state = State.REVEALED
            _events.tryEmit(AdminEvent.SasPending(sas, client))
            s.na
        }

        /** PC'deki karar gelene kadar en fazla [timeout] bekler. */
        suspend fun confirm(timeout: kotlin.time.Duration = 120.seconds): PairingClient {
            synchronized(lock) {
                current()
                if (s.state != State.REVEALED) throw err(BAD_STATE)
                s.state = State.CONFIRMING
            }
            val outcome: Boolean? = withTimeoutOrNull(timeout) {
                select {
                    s.decision.onReceive { it }
                    s.done.onJoin { null }
                }
            }
            synchronized(lock) {
                if (outcome == null) {
                    s.dead?.let { throw RpcException(it.code, it.message) }
                    kill(s, NO_SESSION, "timeout")
                    throw err(TIMEOUT)
                }
                current()
                if (!outcome) {
                    kill(s, NO_SESSION, "rejected")
                    throw err(REJECTED)
                }
                kill(s, NO_SESSION, null)
                val client = s.client!!
                _events.tryEmit(AdminEvent.Completed(client))
                return client
            }
        }

        /** Bağlantı kopunca akışı (ve oturumu) bitirir. */
        fun abort() = synchronized(lock) {
            if (sess === s && s.dead == null) kill(s, NO_SESSION, "cancelled")
        }
    }

    private fun live(): Session {
        val s = sess ?: throw err(NO_SESSION)
        s.dead?.let { throw RpcException(it.code, it.message) }
        if (!now().isBefore(s.offer.expiresAt)) {
            kill(s, EXPIRED, "expired")
            throw err(EXPIRED)
        }
        return s
    }

    private fun checkSecret(s: Session, got: String, want: String) {
        if (MessageDigest.isEqual(got.toByteArray(), want.toByteArray())) return
        s.failures++
        var remaining = MAX_ATTEMPTS - s.failures
        if (remaining <= 0) {
            kill(s, TOO_MANY, "attempts")
            remaining = 0
        }
        throw RpcException(
            ErrorCodes.UNAUTHORIZED, "yanlış kod (kalan deneme: $remaining)",
            JsonObject(mapOf("remainingAttempts" to JsonPrimitive(remaining))),
        )
    }

    private fun kill(s: Session, dead: Dead, reason: String?) {
        s.dead = dead
        s.done.complete()
        if (reason != null) _events.tryEmit(AdminEvent.Failed(reason))
    }

    private fun err(d: Dead) = RpcException(d.code, d.message)

    companion object {
        val TTL: Duration = Duration.ofMinutes(5)
        const val MAX_ATTEMPTS = 5

        private val NO_SESSION = Dead(ErrorCodes.UNAUTHORIZED, "eşleştirme oturumu yok")
        private val EXPIRED = Dead(ErrorCodes.UNAUTHORIZED, "eşleştirme kodunun süresi doldu")
        private val TOO_MANY = Dead(ErrorCodes.UNAUTHORIZED, "çok fazla hatalı deneme")
        private val BUSY = Dead(ErrorCodes.UNAVAILABLE, "başka bir eşleştirme sürüyor")
        private val REJECTED = Dead(ErrorCodes.UNAUTHORIZED, "eşleştirme PC'de reddedildi")
        private val TIMEOUT = Dead(ErrorCodes.UNAVAILABLE, "PC'de onay zaman aşımına uğradı")
        private val BAD_STATE = Dead(ErrorCodes.INVALID_PARAMS, "eşleştirme adımı sıra dışı")

        internal fun b64(b: ByteArray): String = Base64.getUrlEncoder().withoutPadding().encodeToString(b)

        /** base64url (dolgusuz). */
        fun encode(b: ByteArray): String = b64(b)
    }
}
