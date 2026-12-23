package io.rcontrol.agent.bttunnel

import java.io.PipedInputStream
import java.io.PipedOutputStream
import java.net.ConnectException
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class BridgeTest {
    private class Far : Stream {
        val toPhone = PipedOutputStream()
        val fromPhone = PipedInputStream(1 shl 16)
        override val input = PipedInputStream(toPhone, 1 shl 16)
        override val output = PipedOutputStream(fromPhone)
        val closed = CountDownLatch(1)
        override fun close() {
            toPhone.close()
            output.close()
            closed.countDown()
        }
    }

    @Test
    fun `iki yönde aynen taşır, tek bağlantı alır, kopunca Bluetooth da kapanır`() {
        val far = Far()
        val done = CountDownLatch(1)
        val b = Bridge(far) { done.countDown() }
        val port = b.port
        val s = Socket("127.0.0.1", port)
        s.soTimeout = 2000
        val data = ByteArray(40_000) { (it % 251).toByte() }
        s.getOutputStream().write(data)
        assertArrayEquals(data, far.fromPhone.readNBytes(data.size))
        far.toPhone.write(byteArrayOf(1, 2, 3))
        far.toPhone.flush()
        assertArrayEquals(byteArrayOf(1, 2, 3), s.getInputStream().readNBytes(3))
        assertThrows(ConnectException::class.java) { Socket("127.0.0.1", port) }
        s.close()
        assertTrue(far.closed.await(2, TimeUnit.SECONDS) && done.await(2, TimeUnit.SECONDS))
    }

    @Test
    fun `Bluetooth kopunca yerel bağlantı kapanır`() {
        val far = Far()
        val s = Bridge(far).let { Socket("127.0.0.1", it.port) }
        s.soTimeout = 2000
        far.toPhone.close()
        assertEquals(-1, s.getInputStream().read())
    }

    @Test
    fun `kimse bağlanmazsa bırakılır`() {
        val far = Far()
        Bridge(far, acceptMs = 50)
        assertTrue(far.closed.await(2, TimeUnit.SECONDS))
    }
}
