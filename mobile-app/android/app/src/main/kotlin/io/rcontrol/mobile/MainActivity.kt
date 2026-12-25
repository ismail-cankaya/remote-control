package io.rcontrol.mobile

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var agent: AgentChannel? = null
    private var gamepad: GamepadChannel? = null
    private var bluetooth: BluetoothInputChannel? = null
    private var tunnel: BluetoothTunnelChannel? = null
    private var clipboard: ClipboardChannel? = null
    private var pcAudio: PcAudioChannel? = null
    private var backup: io.rcontrol.mobile.backup.PhotoBackupChannel? = null
    private var folderSync: io.rcontrol.mobile.sync.FolderSyncChannel? = null
    private var alerts: io.rcontrol.mobile.alerts.PcAlertsChannel? = null
    private var shortcuts: io.rcontrol.mobile.shortcuts.HomeShortcutsChannel? = null
    private var camera: io.rcontrol.mobile.camera.CameraChannel? = null
    private var call: io.rcontrol.mobile.call.CallChannel? = null
    private var approve: ApproveChannel? = null
    private var child: io.rcontrol.mobile.child.ChildModeChannel? = null
    private var voice: io.rcontrol.mobile.voice.VoiceChannel? = null
    private var visible = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Yeniden kurulan etkinlik eski Intent'i taşır: kısayol ikinci kez açılmasın.
        if (savedInstanceState == null) {
            shortcuts?.opened(intent)
            alerts?.opened(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shortcuts?.opened(intent)
        alerts?.opened(intent)
    }

    override fun onStart() {
        super.onStart()
        visible = true
        bluetooth?.onStart()
        folderSync?.onStart()
    }

    override fun onStop() {
        visible = false
        bluetooth?.onStop()
        folderSync?.onStop()
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        // İzin ekranından dönüş: ajan çalışıyorsa izinleri yeniden okut.
        io.rcontrol.mobile.agent.PermissionWatcher.notifyChanged()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // Pano onResume'da değil, ancak odak gelince okunabilir (Android 10+).
        if (hasFocus) clipboard?.check()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        io.rcontrol.mobile.screen.HotspotNetworkDetector.install()
        AppLanguage.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        DownloadsChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        clipboard = ClipboardChannel(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        gamepad = GamepadChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        bluetooth = BluetoothInputChannel(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
            if (visible) it.onStart()
        }
        tunnel = BluetoothTunnelChannel(applicationContext).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        pcAudio = PcAudioChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        backup = io.rcontrol.mobile.backup.PhotoBackupChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        folderSync = io.rcontrol.mobile.sync.FolderSyncChannel(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
            if (visible) it.onStart()
        }
        alerts = io.rcontrol.mobile.alerts.PcAlertsChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        shortcuts = io.rcontrol.mobile.shortcuts.HomeShortcutsChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        camera = io.rcontrol.mobile.camera.CameraChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        call = io.rcontrol.mobile.call.CallChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        approve = ApproveChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        child = io.rcontrol.mobile.child.ChildModeChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        voice = io.rcontrol.mobile.voice.VoiceChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        agent = AgentChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.dispose()
        voice = null
        child?.dispose()
        child = null
        approve?.dispose()
        approve = null
        agent?.dispose()
        agent = null
        gamepad?.dispose()
        gamepad = null
        bluetooth?.dispose()
        bluetooth = null
        tunnel?.dispose()
        tunnel = null
        clipboard?.dispose()
        clipboard = null
        pcAudio?.dispose()
        pcAudio = null
        backup?.dispose()
        backup = null
        folderSync?.dispose()
        folderSync = null
        alerts?.dispose()
        alerts = null
        shortcuts?.dispose()
        shortcuts = null
        camera?.dispose()
        camera = null
        call?.dispose()
        call = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        folderSync?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        bluetooth?.onPermissionResult()
        backup?.onPermissionResult(requestCode)
        alerts?.onPermissionResult(requestCode)
        camera?.onPermissionResult(requestCode)
        call?.onPermissionResult(requestCode)
        voice?.onPermissionResult(requestCode)
        io.rcontrol.mobile.agent.PermissionWatcher.notifyChanged()
    }
}
