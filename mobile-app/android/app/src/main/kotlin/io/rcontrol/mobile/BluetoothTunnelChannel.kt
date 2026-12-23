package io.rcontrol.mobile

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.bttunnel.Bridge
import io.rcontrol.agent.bttunnel.Stream
import java.io.IOException
import java.util.Collections
import java.util.UUID
import kotlin.concurrent.thread

/**
 * Eşli bilgisayara Bluetooth (RFCOMM) bağlantısı açıp yerel kapısını verir (rc_ui
 * `BluetoothTunnel`, ADR-0042). Çevre taranmaz; yalnız telefonla eşli aygıta bağlanılır.
 */
@SuppressLint("MissingPermission")
class BluetoothTunnelChannel(private val app: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val NAME = "rc/bttunnel"
        private val SERVICE: UUID = UUID.fromString("da425e63-2f63-460e-965d-7000eee4bd2f")
        private const val CONNECT_MS = 15_000L
    }

    private val main = Handler(Looper.getMainLooper())
    private val bridges = Collections.synchronizedSet(mutableSetOf<Bridge>())
    private var methods: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
    }

    fun dispose() {
        methods?.setMethodCallHandler(null)
        methods = null
        bridges.toTypedArray().forEach { it.close() }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "open") return result.notImplemented()
        val address = call.argument<String>("address")!!
        thread(name = "bt-connect", isDaemon = true) {
            var port = 0
            var error: String? = null
            try {
                port = open(address)
            } catch (e: Exception) {
                error = (e as? Refused)?.code ?: "unreachable"
            }
            main.post { if (error == null) result.success(port) else result.error(error, null, null) }
        }
    }

    private class Refused(val code: String) : Exception()

    private fun open(address: String): Int {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            app.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) {
            throw Refused("permission")
        }
        val adapter = app.getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter?.isEnabled != true) throw Refused("off")
        val device = adapter.getRemoteDevice(address)
        // Eşli olmayana bağlanmak sistemin eşleme penceresini açardı.
        if (device.bondState != BluetoothDevice.BOND_BONDED) throw Refused("not_bonded")
        val socket = device.createRfcommSocketToServiceRecord(SERVICE)
        // connect() süre almaz; kapatmak onu hatayla bitirir.
        val timer = Runnable {
            thread(isDaemon = true) {
                try {
                    socket.close()
                } catch (_: IOException) {
                }
            }
        }
        main.postDelayed(timer, CONNECT_MS)
        try {
            socket.connect()
        } catch (e: Exception) {
            socket.close()
            throw e
        } finally {
            main.removeCallbacks(timer)
        }
        val stream = object : Stream {
            override val input = socket.inputStream
            override val output = socket.outputStream
            override fun close() = socket.close()
        }
        val bridge = Bridge(stream) { bridges.remove(it) }
        bridges.add(bridge)
        return bridge.port
    }
}
