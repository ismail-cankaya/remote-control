package io.rcontrol.mobile.call

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Görüşmenin mikrofon izni ve sürekli bildirimi (Dart `SupportHost`). */
class CallChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val ctx = activity.applicationContext
    private var channel: MethodChannel? = null
    private var waiting: MethodChannel.Result? = null
    private val end: () -> Unit = { channel?.invokeMethod("end", null) }

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        CallService.onEnd = end
    }

    fun dispose() {
        channel?.setMethodCallHandler(null)
        channel = null
        waiting = null
        if (CallService.onEnd === end) { // arayüz kapandı: ses de onunla bitti
            CallService.onEnd = null
            CallService.stop()
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "microphone" -> {
                // Bitir düğmeli bildirim görünsün diye bildirim izni de sorulur; verilmese de görüşülür.
                val ask = listOfNotNull(
                    Manifest.permission.RECORD_AUDIO,
                    Manifest.permission.POST_NOTIFICATIONS.takeIf { Build.VERSION.SDK_INT >= 33 },
                ).filterNot(::granted)
                if (granted(Manifest.permission.RECORD_AUDIO)) return result.success(true)
                waiting?.success(false)
                waiting = result
                activity.requestPermissions(ask.toTypedArray(), REQUEST)
            }
            "start" -> {
                val r = CallService.Request(call.argument("name")!!, call.argument("mic")!!)
                if (CallService.start(ctx, r)) result.success(null) else result.error("unavailable", null, null)
            }
            "stop" -> {
                CallService.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(code: Int) {
        if (code != REQUEST) return
        waiting?.success(granted(Manifest.permission.RECORD_AUDIO))
        waiting = null
    }

    private fun granted(permission: String) = ctx.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private companion object {
        const val NAME = "rc/call"
        const val REQUEST = 47808
    }
}
