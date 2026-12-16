package io.rcontrol.mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun onResume() {
        super.onResume()
        // İzin ekranından dönüş: ajan çalışıyorsa izinleri yeniden okut.
        io.rcontrol.mobile.agent.PermissionWatcher.notifyChanged()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DownloadsChannel.register(flutterEngine.dartExecutor.binaryMessenger, applicationContext)
    }
}
