package io.rcontrol.mobile.agent

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import io.rcontrol.agent.bttunnel.Bridge
import io.rcontrol.agent.bttunnel.Stream
import io.rcontrol.mobile.RC_BLUETOOTH_SERVICE
import java.io.IOException
import java.util.Collections
import java.util.concurrent.Semaphore
import kotlin.concurrent.thread

/**
 * Eşli bilgisayarların Bluetooth bağlantılarını ajanın yerel kapısına aktarır (ADR-0042). Ağ
 * bağlantısıyla aynı TLS, parmak izi ve token geçerlidir. Bluetooth kapalıyken ya da izin yokken
 * bekler, açılınca kendiliğinden dinler.
 */
@SuppressLint("MissingPermission")
class BluetoothListener(private val ctx: Context, private val port: Int) {
    @Volatile
    private var stopped = false

    @Volatile
    private var server: BluetoothServerSocket? = null
    private val open = Collections.synchronizedSet(mutableSetOf<BluetoothSocket>())
    private val slots = Semaphore(MAX_CONNECTIONS)
    private val loop = thread(name = "bt-listen", isDaemon = true) { run() }

    fun stop() {
        stopped = true
        loop.interrupt()
        runCatching { server?.close() }
        open.toTypedArray().forEach { runCatching { it.close() } }
    }

    private fun run() {
        while (!stopped) {
            try {
                val s = listen()
                if (s != null) accept(s)
            } catch (e: IOException) {
                if (!stopped) Log.i(TAG, "dinleme kesildi: ${e.message}")
            } catch (e: SecurityException) {
                Log.w(TAG, "Bluetooth izni yok")
            }
            try {
                if (!stopped) Thread.sleep(RETRY_MS)
            } catch (_: InterruptedException) {
                return
            }
        }
    }

    private fun listen(): BluetoothServerSocket? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            ctx.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) {
            return null
        }
        val adapter = ctx.getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter?.isEnabled != true) return null
        return adapter.listenUsingRfcommWithServiceRecord("Remote Control", RC_BLUETOOTH_SERVICE)
    }

    private fun accept(s: BluetoothServerSocket) = s.use {
        server = s
        while (!stopped) {
            val c = s.accept()
            if (!slots.tryAcquire()) {
                c.close()
                continue
            }
            open.add(c)
            if (stopped) runCatching { c.close() }
            thread(name = "bt-relay", isDaemon = true) {
                try {
                    Bridge.relay(
                        object : Stream {
                            override val input = c.inputStream
                            override val output = c.outputStream
                            override fun close() = c.close()
                        },
                        port,
                    )
                } catch (e: IOException) {
                    Log.i(TAG, "bağlantı aktarılamadı: ${e.message}")
                } finally {
                    open.remove(c)
                    runCatching { c.close() }
                    slots.release()
                }
            }
        }
    }

    private companion object {
        const val TAG = "BluetoothListener"
        const val MAX_CONNECTIONS = 3
        const val RETRY_MS = 15_000L
    }
}
