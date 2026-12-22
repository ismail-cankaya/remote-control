package io.rcontrol.mobile

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Metin seçme (`ACTION_PROCESS_TEXT`) ve paylaşma (`ACTION_SEND`) menüsündeki "Bilgisayara gönder"
 * (ADR-0043 §9). Öbür uygulamanın üstünde saydam açılır; işi Dart'taki `sendTextMain` yapar
 * (rc_ui `SendTextSheet`). Metin günlüğe yazılmaz.
 */
class SendTextActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android etkinliği yeniden kurdu: aynı metin ikinci kez gönderilmesin.
        if (savedInstanceState != null) finish()
    }

    override fun getDartEntrypointFunctionName() = "sendTextMain"

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rc/send_text").setMethodCallHandler { call, result ->
            when (call.method) {
                "text" -> result.success(text())
                "close" -> {
                    result.success(null)
                    finish()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun text(): String {
        val key = if (intent.action == Intent.ACTION_PROCESS_TEXT) Intent.EXTRA_PROCESS_TEXT else Intent.EXTRA_TEXT
        return intent.getCharSequenceExtra(key)?.toString().orEmpty()
    }
}
