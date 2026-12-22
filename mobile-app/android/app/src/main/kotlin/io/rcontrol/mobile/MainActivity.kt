package io.rcontrol.mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var agent: AgentChannel? = null
    private var gamepad: GamepadChannel? = null

    override fun onResume() {
        super.onResume()
        // İzin ekranından dönüş: ajan çalışıyorsa izinleri yeniden okut.
        io.rcontrol.mobile.agent.PermissionWatcher.notifyChanged()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DownloadsChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        ClipboardChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
        gamepad = GamepadChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
        agent = AgentChannel(this).also { it.register(flutterEngine.dartExecutor.binaryMessenger) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        agent?.dispose()
        agent = null
        gamepad?.dispose()
        gamepad = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        io.rcontrol.mobile.agent.PermissionWatcher.notifyChanged()
    }
}
