package io.rcontrol.agent.pairing

import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.yield
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.security.SecureRandom
import java.time.Duration
import java.time.Instant
import kotlin.time.Duration.Companion.seconds

class PairingSessionTest {
    private var now = Instant.parse("2026-12-17T10:00:00Z")
    private val fp = ByteArray(32) { it.toByte() }
    private val session = PairingSession(fp, { now }, SecureRandom())
    private val phone = PairingClient("c-1", "Masaüstü", "windows")

    private fun code(e: () -> Unit): String = assertThrows(RpcException::class.java) { e() }.code

    private fun wrongCode(offer: PairingOffer) = if (offer.code == "000000") "000001" else "000000"

    @Test
    fun `wrong code decrements remainingAttempts`() {
        val offer = session.start()
        val e = assertThrows(RpcException::class.java) { session.begin(wrongCode(offer), phone) }
        assertEquals(ErrorCodes.UNAUTHORIZED, e.code)
        assertEquals(4, e.data!!.jsonObject["remainingAttempts"]!!.jsonPrimitive.int)
        val e2 = assertThrows(RpcException::class.java) { session.claim("yanlış", phone) }
        assertEquals(3, e2.data!!.jsonObject["remainingAttempts"]!!.jsonPrimitive.int)
    }

    @Test
    fun `five failures end session`() = runTest {
        val offer = session.start()
        val events = mutableListOf<AdminEvent>()
        val job = backgroundScope.async { session.events.collect { events += it } }
        yield()
        repeat(5) { code { session.begin(wrongCode(offer), phone) } }
        // Doğru kod artık işe yaramaz.
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.begin(offer.code, phone) })
        yield()
        assertTrue(events.contains(AdminEvent.Failed("attempts")), "$events")
        job.cancel()
    }

    @Test
    fun `expired session unauthorized`() {
        val offer = session.start()
        assertEquals(now.plus(Duration.ofMinutes(5)), offer.expiresAt)
        now = now.plus(Duration.ofMinutes(5))
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.begin(offer.code, phone) })
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.claim(offer.qrSecret, phone) })
    }

    @Test
    fun `no session unauthorized`() {
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.claim("x", phone) })
    }

    @Test
    fun `qr path rejects code and code path rejects secret`() {
        val offer = session.start()
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.claim(offer.code, phone) })
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.begin(offer.qrSecret, phone) })
        session.claim(offer.qrSecret, phone)
        // Oturum bir kez kullanılınca biter.
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.claim(offer.qrSecret, phone) })
    }

    @Test
    fun `second SAS flow unavailable`() {
        val offer = session.start()
        session.begin(offer.code, phone)
        assertEquals(ErrorCodes.UNAVAILABLE, code { session.begin(offer.code, phone) })
        assertEquals(ErrorCodes.UNAVAILABLE, code { session.claim(offer.qrSecret, phone) })
    }

    @Test
    fun `reveal before begin or twice is invalid_params`() {
        val offer = session.start()
        val (flow, _) = session.begin(offer.code, phone)
        flow.reveal(ByteArray(32))
        assertEquals(ErrorCodes.INVALID_PARAMS, code { flow.reveal(ByteArray(32)) })
        assertEquals(ErrorCodes.INVALID_PARAMS, code { session.decide(true).let { session.decide(true) } })
    }

    @Test
    fun `commitment matches revealed nonce and sas is emitted`() = runTest {
        val offer = session.start()
        val events = mutableListOf<AdminEvent>()
        val job = backgroundScope.async { session.events.collect { events += it } }
        yield()
        val (flow, commitment) = session.begin(offer.code, phone)
        val nc = ByteArray(32) { 7 }
        val na = flow.reveal(nc)
        assertTrue(commitment.contentEquals(Sas.commitment(na)))
        yield()
        assertEquals(AdminEvent.SasPending(Sas.code(na, nc, fp, phone.id), phone), events.single())
        job.cancel()
    }

    @Test
    fun `confirm waits for decide`() = runTest {
        val offer = session.start()
        val (flow, _) = session.begin(offer.code, phone)
        flow.reveal(ByteArray(32))
        val r = async { flow.confirm(120.seconds) }
        yield()
        assertTrue(r.isActive)
        session.decide(true)
        assertEquals(phone, r.await())
    }

    @Test
    fun `confirm times out after 120s → unavailable`() = runTest {
        val offer = session.start()
        val (flow, _) = session.begin(offer.code, phone)
        flow.reveal(ByteArray(32))
        val e = runCatching { flow.confirm(120.seconds) }.exceptionOrNull() as RpcException
        assertEquals(ErrorCodes.UNAVAILABLE, e.code)
        assertEquals(120_000, testScheduler.currentTime)
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.begin(offer.code, phone) })
    }

    @Test
    fun `rejected → unauthorized and session ends`() = runTest {
        val offer = session.start()
        val (flow, _) = session.begin(offer.code, phone)
        flow.reveal(ByteArray(32))
        session.decide(false) // karar onaydan önce gelebilir
        val e = runCatching { flow.confirm(120.seconds) }.exceptionOrNull() as RpcException
        assertEquals(ErrorCodes.UNAUTHORIZED, e.code)
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.begin(offer.code, phone) })
    }

    @Test
    fun `abort of flow ends session with cancelled`() = runTest {
        val offer = session.start()
        val events = mutableListOf<AdminEvent>()
        val job = backgroundScope.async { session.events.collect { events += it } }
        yield()
        val (flow, _) = session.begin(offer.code, phone)
        flow.abort()
        yield()
        assertEquals(listOf(AdminEvent.Failed("cancelled")), events)
        assertEquals(ErrorCodes.UNAUTHORIZED, code { session.claim(offer.qrSecret, phone) })
        job.cancel()
    }
}
