package io.rcontrol.mobile.child

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.child.ChildMode
import io.rcontrol.mobile.agent.RcAccessibilityService
import java.util.concurrent.Executors

/**
 * Çocuk modu ayarlarının Flutter tarafı (`child_mode_page.dart`).
 * - `get` → `{apps, minutes, biometric, password, finger, access}`
 * - `set {apps, minutes, biometric}`, `password {password}` (4–12 rakam)
 * - `start` → null ya da neden: `access` · `password` · `apps`
 */
class ChildModeChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val ctx = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "rc/childMode").also { it.setMethodCallHandler(this) }
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        work.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val mode = PhoneChildMode.mode(ctx)
        when (call.method) {
            "get" -> later(result) {
                val c = mode.config
                mapOf(
                    "apps" to c.apps.toList(), "minutes" to c.minutes, "biometric" to c.biometric,
                    "password" to PhoneChildMode.vault(ctx).passwordSet,
                    "finger" to ExitActivity.available(ctx), "access" to RcAccessibilityService.connected,
                )
            }
            "set" -> later(result) {
                val c = ChildMode.Config(
                    call.argument<List<String>>("apps")!!.toSet(), call.argument<Int>("minutes")!!, call.argument<Boolean>("biometric")!!,
                )
                check(mode.configure(c)) { "çocuk modu açık ya da süre geçersiz" }
            }
            "password" -> later(result) {
                val p = call.argument<String>("password")!!
                require(PIN.matches(p)) { "parola 4-12 rakam olmalı" }
                // Erişilebilirlik kapatılmışsa mod zaten işlemiyor: unutan böyle yeni parola koyar.
                check(!mode.active || !RcAccessibilityService.connected) { "çocuk modu açık" }
                mode.stop()
                PhoneChildMode.vault(ctx).setPassword(p)
            }
            "start" -> result.success(
                when {
                    !RcAccessibilityService.connected -> "access"
                    !PhoneChildMode.vault(ctx).passwordSet -> "password"
                    !mode.start() -> "apps"
                    else -> {
                        RcAccessibilityService.childMode?.refresh()
                        null
                    }
                },
            )
            else -> result.notImplemented()
        }
    }

    private fun later(result: MethodChannel.Result, block: () -> Any?) = work.execute {
        val r = runCatching(block)
        main.post {
            r.onSuccess { result.success(if (it is Unit) null else it) }.onFailure {
                Log.w("ChildMode", "yapılamadı", it)
                result.error("failed", null, null)
            }
        }
    }

    private companion object {
        val PIN = Regex("[0-9]{4,${ChildCover.MAX_PIN}}")
    }
}
