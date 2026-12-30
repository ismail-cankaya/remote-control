package io.rcontrol.mobile

import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.backup.target
import io.rcontrol.mobile.backup.toMap
import io.rcontrol.mobile.share.ShareService
import io.rcontrol.mobile.share.SharedFiles
import kotlin.concurrent.thread

/**
 * Metin seçme (`ACTION_PROCESS_TEXT`) ve paylaşma (`ACTION_SEND`) menüsündeki "Bilgisayara gönder"
 * (ADR-0043 §9, dosyalar ADR-0052). Öbür uygulamanın üstünde saydam açılır; işi Dart'taki
 * `sendTextMain` yapar (rc_ui `SendTextSheet`, `SendFilesSheet`). İçerik günlüğe yazılmaz.
 */
class SendTextActivity : FlutterActivity() {
    private var files: List<Uri> = emptyList()
    private var names: List<String> = emptyList()
    private var job = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android etkinliği yeniden kurdu: aynı içerik ikinci kez gönderilmesin.
        if (savedInstanceState != null) return finish()
        val function = if (SharedFiles.of(this, intent).isEmpty()) "app" else "files"
        if (AgentService.lock(this).closed(function)) {
            Toast.makeText(this, localized(R.string.function_locked), Toast.LENGTH_LONG).show()
            finish()
        }
    }

    override fun onDestroy() {
        ShareService.Center.forget(job)
        super.onDestroy()
    }

    override fun getDartEntrypointFunctionName() = "sendTextMain"

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rc/send_text")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "text" -> result.success(text())
                "files" -> thread { // adı öbür uygulama verir: yavaş olabilir
                    val uris = SharedFiles.of(this, intent)
                    val found = SharedFiles(this).let { s -> uris.map(s::name) }
                    runOnUiThread {
                        files = uris
                        names = found
                        result.success(found)
                    }
                }
                "metered" -> result.success(getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered)
                "last" -> result.success(prefs().getString("last", null))
                "send" -> try {
                    val to = target(call.arguments()!!).copy(monthly = false)
                    job = ShareService.Center.start(
                        applicationContext, to, call.argument<String>("name")!!, files, names.joinToString(", "),
                    ) { p -> channel.invokeMethod("progress", p.toMap(to.deviceId)) }
                    prefs().edit().putString("last", to.deviceId).apply()
                    result.success(null)
                } catch (e: RuntimeException) {
                    Log.w("Share", "başlatılamadı", e)
                    result.error("failed", null, null)
                }
                "close" -> {
                    result.success(null)
                    finish()
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Son gönderilen bilgisayar; listede başa gelir. */
    private fun prefs() = getSharedPreferences("share", MODE_PRIVATE)

    private fun text(): String {
        val key = if (intent.action == Intent.ACTION_PROCESS_TEXT) Intent.EXTRA_PROCESS_TEXT else Intent.EXTRA_TEXT
        return intent.getCharSequenceExtra(key)?.toString().orEmpty()
    }
}
