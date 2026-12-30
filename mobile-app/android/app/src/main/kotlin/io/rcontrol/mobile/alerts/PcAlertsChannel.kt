package io.rcontrol.mobile.alerts

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.alerts.AlertSubscription
import java.util.concurrent.Executors

/** Uyarı ayarlarının Flutter tarafı (rc_ui `PcAlerts`). */
class PcAlertsChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val ctx = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private var methods: MethodChannel? = null
    private var permission: MethodChannel.Result? = null

    /** Mesaj bildiriminden istenen ve Flutter'ın henüz almadığı konuşma. */
    private var chat: String? = null

    /** Ek süre bildiriminden istenen bilgisayar. */
    private var balance: String? = null

    /** Güvenlik ağı bildiriminden istenen cihaz. */
    private var guard: String? = null

    /** Ayar kilidi bildiriminden istenen bilgisayar. */
    private var lock: String? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, "rc/pcAlerts").also { it.setMethodCallHandler(this) }
    }

    fun dispose() {
        methods?.setMethodCallHandler(null)
        permission = null
        work.shutdown()
    }

    /** Etkinlik bu Intent ile açıldı; bir bildirimden değilse bir şey yapmaz. */
    fun opened(intent: Intent) {
        if (intent.action !in PcAlertService.OPEN_ACTIONS) return
        // "Son uygulamalar"dan dönüş eski Intent'i yineler.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val id = intent.data?.schemeSpecificPart ?: return
        when (intent.action) {
            PcAlertService.OPEN_CHAT -> {
                chat = id
                methods?.invokeMethod("chat", null)
            }
            PcAlertService.OPEN_BALANCE -> {
                balance = id
                methods?.invokeMethod("balance", null)
            }
            PcAlertService.OPEN_LOCK -> {
                lock = id
                methods?.invokeMethod("lock", null)
            }
            else -> {
                guard = id
                methods?.invokeMethod("guard", null)
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val store = PcAlertService.store(ctx)
        when (call.method) {
            "get" -> later(result) {
                store.get(call.argument<String>("deviceId")!!)?.let { mapOf("kinds" to it.kinds.toList(), "error" to it.error) }
            }
            "set" -> later(result) {
                val next = subscription(call.arguments()!!)
                val old = store.get(next.deviceId)
                if (next.kinds.isEmpty()) {
                    store.remove(next.deviceId)
                } else {
                    store.put(if (old == null) next else next.copy(epoch = old.epoch, after = old.after, messageId = old.messageId, locked = old.locked, seenAt = old.seenAt))
                }
                PcAlertService.refresh(ctx)
            }
            "sync" -> later(result) {
                val before = store.list()
                store.sync(call.argument<List<Map<String, Any?>>>("agents")!!.map(::subscription))
                // Uygulama her açılışta eşitler; değişiklik yoksa süren dinleme kesilmesin.
                if (before != store.list() || !started) PcAlertService.refresh(ctx)
                started = true
            }
            "messagesRead" -> later(result) {
                PcAlertService.messagesRead(ctx, call.argument<String>("deviceId")!!, call.argument<Number>("upTo")!!.toLong())
            }
            "takeChat" -> {
                result.success(chat)
                chat = null
            }
            "takeBalance" -> {
                result.success(balance)
                balance = null
            }
            "takeLock" -> {
                result.success(lock)
                lock = null
            }
            "takeGuard" -> {
                result.success(guard)
                guard = null
            }
            "ask" -> if (notificationsAllowed()) {
                result.success(true)
            } else {
                permission?.success(false)
                permission = result
                activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST)
            }
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(code: Int) {
        if (code != REQUEST) return
        permission?.success(notificationsAllowed())
        permission = null
    }

    private fun notificationsAllowed() = Build.VERSION.SDK_INT < 33 ||
        ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun subscription(m: Map<String, Any?>) = AlertSubscription(
        deviceId = m["deviceId"] as String,
        name = m["name"] as String,
        hosts = (m["hosts"] as List<*>).map { h -> (h as Map<*, *>).let { it["host"] as String to (it["port"] as Number).toInt() } },
        fingerprint = m["fingerprint"] as String,
        token = m["token"] as String,
        kinds = (m["kinds"] as? List<*>)?.map { it as String }?.toSet() ?: emptySet(),
        bluetoothAddress = m["bluetoothAddress"] as String?,
        phone = m["phone"] == true,
    )

    private fun later(result: MethodChannel.Result, block: () -> Any?) = work.execute {
        val r = runCatching(block)
        main.post {
            r.onSuccess { result.success(if (it is Unit) null else it) }.onFailure {
                Log.w("PcAlerts", "ayar yazılamadı", it)
                result.error("failed", null, null)
            }
        }
    }

    private companion object {
        const val REQUEST = 47804

        /** Bu süreçte servis en az bir kez başlatıldı. */
        @Volatile
        var started = false
    }
}
