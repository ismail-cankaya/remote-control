package io.rcontrol.agent.backup

import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit.SECONDS
import javax.net.ssl.SSLHandshakeException
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue

class AddressPickerTest {
    private fun ip(i: Int) = "10.0.0.$i" to 47800

    @Test
    fun `yanit vermeyen adresler acik olani bekletmez`() {
        val hold = CountDownLatch(1)
        val picker = AddressPicker({ if (it == ip(9)) true else hold.await(30, SECONDS) && false })
        val started = System.nanoTime()
        assertEquals(ip(9), picker.pick((1..9).map(::ip)))
        assertTrue(System.nanoTime() - started < 5_000_000_000)
        hold.countDown()
    }

    @Test
    fun `hicbiri yanit vermezse ya da yoklama hata verirse null`() {
        assertNull(AddressPicker({ false }).pick((1..3).map(::ip)))
        assertNull(AddressPicker({ throw IllegalArgumentException() }).pick(listOf(ip(1))))
        assertNull(AddressPicker({ true }).pick(emptyList()))
        val hold = CountDownLatch(1)
        assertNull(AddressPicker({ hold.await(30, SECONDS) }, limitMs = 50).pick(listOf(ip(1))))
        hold.countDown()
    }

    @Test
    fun `kimligi tutmayan adres digerlerinden sonraya kalir`() {
        var open = setOf(ip(1), ip(2))
        val picker = AddressPicker({ it in open })
        picker.failed(ip(1), IOException(SSLHandshakeException("parmak izi")))
        repeat(20) { assertEquals(ip(2), picker.pick(listOf(ip(1), ip(2)))) }
        open = setOf(ip(1))
        assertEquals(ip(1), picker.pick(listOf(ip(1), ip(2))))
        // Olağan kopma adresi geriye atmaz.
        picker.failed(ip(1), IOException("koptu"))
        assertEquals(ip(1), picker.pick(listOf(ip(1), ip(2))))
    }
}
