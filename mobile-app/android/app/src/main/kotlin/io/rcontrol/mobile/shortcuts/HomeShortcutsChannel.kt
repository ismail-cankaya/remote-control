package io.rcontrol.mobile.shortcuts

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.quick.QuickTarget
import java.util.concurrent.Executors

/** Kısayol ayarının ve kısayoldan açılan sayfanın Flutter tarafı (rc_ui `HomeShortcuts`). */
class HomeShortcutsChannel(activity: Activity) : MethodChannel.MethodCallHandler {
    private val ctx = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private var methods: MethodChannel? = null

    /** Kısayoldan istenen ve Flutter'ın henüz almadığı sayfa. */
    private var page: String? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, "rc/homeShortcuts").also { it.setMethodCallHandler(this) }
    }

    fun dispose() {
        methods?.setMethodCallHandler(null)
        methods = null
        work.shutdown()
    }

    /** Etkinlik bu Intent ile açıldı; kısayoldan değilse bir şey yapmaz. */
    fun opened(intent: Intent) {
        // "Son uygulamalar"dan dönüş eski Intent'i yineler.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        page = when (intent.action) {
            HomeShortcuts.OPEN_INPUT -> "input"
            HomeShortcuts.OPEN_SETTINGS -> "settings"
            else -> return
        }
        methods?.invokeMethod("opened", null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val store = HomeShortcuts.store(ctx)
        when (call.method) {
            "target" -> later(result) { store.target()?.deviceId }
            "choose" -> later(result) {
                store.choose(call.arguments<Map<String, Any?>>()?.let(::target))
                main.post { HomeShortcuts.targetChanged(ctx) }
            }
            "sync" -> later(result) {
                val before = store.target()
                store.sync(call.argument<List<Map<String, Any?>>>("agents")!!.map(::target))
                val now = store.target()
                if (now?.deviceId != before?.deviceId || now?.name != before?.name) main.post { HomeShortcuts.targetChanged(ctx) }
            }
            "take" -> {
                val p = page
                page = null
                if (p == null) result.success(null) else later(result) { mapOf("page" to p, "deviceId" to store.target()?.deviceId) }
            }
            else -> result.notImplemented()
        }
    }

    private fun target(m: Map<String, Any?>) = QuickTarget(
        deviceId = m["deviceId"] as String,
        name = m["name"] as String,
        hosts = (m["hosts"] as List<*>).map { h -> (h as Map<*, *>).let { it["host"] as String to (it["port"] as Number).toInt() } },
        fingerprint = m["fingerprint"] as String,
        token = m["token"] as String,
        bluetoothAddress = m["bluetoothAddress"] as String?,
        clientId = m["clientId"] as? String ?: "",
        clientName = m["clientName"] as? String ?: "",
    )

    private fun later(result: MethodChannel.Result, block: () -> Any?) = work.execute {
        val r = runCatching(block)
        main.post {
            // Unit ve Boolean yerine null: platform kanalından yalnız veri geçer.
            r.onSuccess { result.success(it.takeIf { v -> v is String || v is Map<*, *> }) }.onFailure {
                Log.w("Shortcuts", "ayar yazılamadı", it)
                result.error("failed", null, null)
            }
        }
    }
}
