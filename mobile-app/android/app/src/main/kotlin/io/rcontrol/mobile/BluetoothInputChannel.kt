package io.rcontrol.mobile

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.btinput.HidHost
import io.rcontrol.agent.btinput.HidMachine
import io.rcontrol.agent.btinput.HidPhase
import io.rcontrol.agent.btinput.HidPort
import io.rcontrol.agent.btinput.HidState

/**
 * Telefonun Bluetooth klavye, fare ve kol olması (rc_ui `BtInputDevice`, ADR-0041). Kararlar
 * [HidMachine]'dedir; burada yalnız Android çağrıları durur. Raporlar ve adresler günlüğe
 * yazılmaz. İzin her çağrıdan önce [permitted] ile denetlenir.
 */
@SuppressLint("MissingPermission")
class BluetoothInputChannel(private val activity: Activity) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    HidPort {
    companion object {
        const val NAME = "rc/btinput"
        const val PERMISSION_REQUEST = 4101
        const val VISIBLE_SECONDS = 120

        /** `hid_reports.dart` `HidId.keyboard`. */
        private const val KEYBOARD = 1

        /** Kapanışta boş raporlar ve kayıt silme bittikten sonra profil bırakılır. */
        private const val TEARDOWN_MS = 1500L
        private val PERMISSIONS =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE)
            } else {
                emptyArray()
            }
    }

    private val app: Context = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val adapter: BluetoothAdapter? = app.getSystemService(BluetoothManager::class.java)?.adapter
    private val machine = HidMachine(this)
    private var descriptor = ByteArray(0)
    private var hid: BluetoothHidDevice? = null
    private var listener: Listener? = null
    private var state = HidState()
    private var sink: EventChannel.EventSink? = null
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null

    /** Bildirimdeki düğmelerin klavye raporları. */
    private var taps: Map<String, ByteArray> = emptyMap()

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                BluetoothAdapter.ACTION_STATE_CHANGED ->
                    when (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1)) {
                        BluetoothAdapter.STATE_ON -> machine.onRadio(true)
                        BluetoothAdapter.STATE_TURNING_OFF, BluetoothAdapter.STATE_OFF -> machine.onRadio(false)
                    }
                BluetoothDevice.ACTION_ACL_CONNECTED -> linked(intent, true)
                BluetoothDevice.ACTION_ACL_DISCONNECTED -> linked(intent, false)
                else -> machine.refresh()
            }
        }
    }

    @Suppress("DEPRECATION") // Tür güvenli olanı API 33 ister.
    private fun linked(intent: Intent, on: Boolean) {
        val d: BluetoothDevice? = intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        d?.let { machine.onLink(it.address, on) }
    }

    /** Her istek kendi dinleyicisini taşır: bırakılmış nesnenin geç yanıtı yok sayılır. */
    private inner class Listener : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (this !== listener) {
                adapter?.closeProfileProxy(profile, proxy)
                return
            }
            hid = proxy as? BluetoothHidDevice
            if (hid != null) machine.onProfile()
        }

        override fun onServiceDisconnected(profile: Int) {
            if (this !== listener) return
            closeProfile()
            machine.onProfileLost()
        }
    }

    /** Kayıt [Context.getMainExecutor] ile yapılır: çağrılar ana iş parçacığında gelir. */
    private val callback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) =
            machine.onRegistered(registered)

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> machine.onConnection(device.address, true)
                BluetoothProfile.STATE_DISCONNECTED -> machine.onConnection(device.address, false)
            }
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            val input = type == BluetoothHidDevice.REPORT_TYPE_INPUT
            val data = if (input) machine.report(device.address, id.toInt()) else null
            guarded {
                if (data == null) {
                    hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
                } else {
                    hid?.replyReport(device, type, id, data)
                }
            }
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            guarded { hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS) }
            if (type == BluetoothHidDevice.REPORT_TYPE_OUTPUT) leds(device, data)
        }

        override fun onInterruptData(device: BluetoothDevice, reportId: Byte, data: ByteArray) = leds(device, data)

        private fun leds(device: BluetoothDevice, data: ByteArray) {
            // Tek çıkış raporu klavye ışıklarıdır.
            data.firstOrNull()?.let { machine.onLeds(device.address, it.toInt()) }
        }
    }

    fun register(messenger: BinaryMessenger) {
        BtInputService.onAction = ::onNotification
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/state").also { it.setStreamHandler(this) }
        val filter = IntentFilter().apply {
            addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            addAction(BluetoothDevice.ACTION_NAME_CHANGED)
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
        }
        // Yalnız sistemin gönderebildiği yayınlar; Bluetooth ayrı kimlikle çalıştığı için EXPORTED.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            app.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            app.registerReceiver(receiver, filter)
        }
    }

    fun dispose() {
        machine.close()
        BtInputService.onAction = null
        BtInputService.stop()
        sink = null
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
        app.unregisterReceiver(receiver)
        main.postDelayed(::closeProfile, TEARDOWN_MS)
    }

    private fun onNotification(action: String) {
        when (action) {
            BtInputService.PREVIOUS -> taps["previous"]?.let { machine.tap(KEYBOARD, it) }
            BtInputService.NEXT -> taps["next"]?.let { machine.tap(KEYBOARD, it) }
            BtInputService.DISCONNECT -> machine.disconnect()
        }
    }

    fun onStart() = machine.onVisible()
    fun onStop() = machine.onHidden()
    fun onPermissionResult() = machine.refresh()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            var out: Any? = null
            when (call.method) {
                "open" -> {
                    descriptor = call.argument<ByteArray>("descriptor")!!
                    machine.open(call.argument<Map<Int, ByteArray>>("idle")!!, call.argument<String>("host"))
                }
                "background" -> {
                    taps = call.argument<Map<String, ByteArray>>("taps")!!
                    machine.background = call.argument<Boolean>("on")!!
                    hold()
                }
                "computers" -> if (permitted() && enabled()) out = hosts().filter { it.computer }.map(::encode)
                "close" -> machine.close()
                "retry" -> machine.retry()
                "requestPermission" -> requestPermission()
                "openSettings" -> activity.startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                "enableBluetooth" -> activity.startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))
                "discoverable" -> activity.startActivity(
                    Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                        .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, VISIBLE_SECONDS),
                )
                "connect" -> machine.connect(call.argument<String>("address")!!)
                "disconnect" -> machine.disconnect()
                "answer" -> machine.answer(call.argument<Boolean>("accept") == true)
                "send" -> out = machine.send(call.argument<Int>("id")!!, call.argument<ByteArray>("data")!!)
                else -> return result.notImplemented()
            }
            result.success(out)
        } catch (e: RuntimeException) {
            result.error("failed", e.javaClass.simpleName, null)
        }
    }

    /** Kalıcı reddedildiyse sistem sormaz: uygulamanın ayarları açılır. */
    private fun requestPermission() {
        if (PERMISSIONS.any(activity::shouldShowRequestPermissionRationale)) return askPermission()
        activity.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", app.packageName, null)),
        )
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        this.sink = sink
        sink.success(encode(state))
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun encode(h: HidHost) = mapOf("address" to h.address, "name" to h.name, "computer" to h.computer)

    private fun encode(s: HidState) = mapOf(
        "phase" to s.phase.name,
        "hosts" to s.hosts.map(::encode),
        "host" to s.host?.let(::encode),
        "pending" to s.pending?.let(::encode),
        "notice" to s.notice?.name,
        "capsLock" to s.capsLock,
    )

    // --- HidPort ---

    override val present get() = adapter != null

    override fun permitted() =
        PERMISSIONS.all { app.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    override fun askPermission() = activity.requestPermissions(PERMISSIONS, PERMISSION_REQUEST)

    override fun enabled() = adapter?.isEnabled == true

    override fun openProfile(): Boolean {
        closeProfile()
        val l = Listener().also { listener = it }
        return adapter?.getProfileProxy(app, l, BluetoothProfile.HID_DEVICE) == true
    }

    override fun closeProfile() {
        listener = null
        hid?.let { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, it) }
        hid = null
    }

    override fun register(): Boolean = guarded {
        hid?.registerApp(
            BluetoothHidDeviceAppSdpSettings(
                "Uzaktan Kontrol",
                "Klavye, fare ve oyun kolu",
                "Uzaktan Kontrol",
                BluetoothHidDevice.SUBCLASS1_COMBO,
                descriptor,
            ),
            null,
            null,
            app.mainExecutor,
            callback,
        )
    }

    override fun unregister() {
        guarded { hid?.unregisterApp() }
    }

    override fun hosts(): List<HidHost> = try {
        adapter?.bondedDevices.orEmpty().map {
            HidHost(
                it.address,
                it.name ?: "",
                it.bluetoothClass?.majorDeviceClass == BluetoothClass.Device.Major.COMPUTER,
            )
        }.sortedWith(compareBy({ !it.computer }, { it.name.lowercase() }))
    } catch (_: SecurityException) {
        emptyList()
    }

    private fun device(address: String): BluetoothDevice? = adapter?.getRemoteDevice(address)

    override fun isConnected(address: String) = guarded {
        hid?.getConnectionState(device(address)) == BluetoothProfile.STATE_CONNECTED
    }

    override fun connect(address: String) = guarded { hid?.connect(device(address)) }

    override fun disconnect(address: String) {
        guarded { hid?.disconnect(device(address)) }
    }

    override fun send(address: String, id: Int, report: ByteArray) =
        guarded { hid?.sendReport(device(address), id, report) }

    /** İzin arada geri alınabilir ya da hizmet kapanabilir: çağrı başarısız sayılır. */
    private inline fun guarded(call: () -> Boolean?): Boolean = try {
        call() == true
    } catch (_: SecurityException) {
        false
    } catch (_: IllegalArgumentException) {
        false
    }

    override fun after(ms: Long, block: () -> Unit): () -> Unit {
        val r = Runnable(block)
        main.postDelayed(r, ms)
        return { main.removeCallbacks(r) }
    }

    override fun changed(state: HidState) {
        if (state == this.state) return
        this.state = state
        hold()
        sink?.success(encode(state))
    }

    /** Servis uygulama öndeyken başlatılır: Android 12'den beri arkadan başlatılamaz. */
    private fun hold() {
        if (machine.background && state.phase == HidPhase.connected) {
            BtInputService.start(app, state.host?.name.orEmpty())
        } else {
            BtInputService.stop()
        }
    }

    override fun holding() = BtInputService.active
}
