package io.rcontrol.agent.bttunnel

import java.io.Closeable
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/** Açık bir Bluetooth akışı. */
interface Stream : Closeable {
    val input: InputStream
    val output: OutputStream
}

/**
 * Yerel kapı ile Bluetooth akışı arasında bayt kopyalar (ADR-0042 §2). Kapı yalnız 127.0.0.1'dedir
 * ve tek bağlantı alır. TLS uçtan ucadır: köprü içeriği görmez, güven kararı vermez.
 */
class Bridge(private val far: Stream, acceptMs: Int = 10_000, private val onClosed: (Bridge) -> Unit = {}) : Closeable {
    private val server = ServerSocket(0, 1, InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1)))
    private val closed = AtomicBoolean()

    @Volatile private var near: Socket? = null

    val port: Int get() = server.localPort

    init {
        server.soTimeout = acceptMs
        thread(name = "bt-bridge", isDaemon = true) {
            try {
                val s = server.use { it.accept() }
                near = s
                s.tcpNoDelay = true
                if (closed.get()) return@thread s.close()
                thread(name = "bt-bridge-up", isDaemon = true) { pump(s.getInputStream(), far.output) }
                pump(far.input, s.getOutputStream())
            } catch (_: Exception) {
                close()
            }
        }
    }

    /** Bir yön bitince ikisi de kapanır: üstteki protokol yarım kapanma kullanmaz. */
    private fun pump(from: InputStream, to: OutputStream) {
        copy(from, to)
        close()
    }

    companion object {
        /** Kabul edilen Bluetooth akışını yerel [port] kapısına bağlar; iki yön bitene kadar döner. */
        fun relay(far: Stream, port: Int) {
            far.use {
                Socket(InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1)), port).use { near ->
                    near.tcpNoDelay = true
                    val up = thread(name = "bt-relay-up", isDaemon = true) {
                        copy(near.getInputStream(), far.output)
                        closeBoth(far, near)
                    }
                    copy(far.input, near.getOutputStream())
                    closeBoth(far, near)
                    up.join()
                }
            }
        }

        private fun closeBoth(a: Closeable, b: Closeable) {
            runCatching { a.close() }
            runCatching { b.close() }
        }

        private fun copy(from: InputStream, to: OutputStream) {
            try {
                val b = ByteArray(16 * 1024)
                while (true) {
                    val n = from.read(b)
                    if (n < 0) break
                    to.write(b, 0, n)
                    to.flush()
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun close() {
        if (!closed.compareAndSet(false, true)) return
        for (c in listOf(server, near, far)) {
            try {
                c?.close()
            } catch (_: Exception) {
            }
        }
        onClosed(this)
    }
}
