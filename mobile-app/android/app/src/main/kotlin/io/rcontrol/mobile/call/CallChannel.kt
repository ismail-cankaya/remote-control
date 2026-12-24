package io.rcontrol.mobile.call

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.camera.CameraPhase
import io.rcontrol.mobile.agent.AgentService

/** Görüşmenin mikrofon ve kamera izni ile sürekli bildirimi (Dart `SupportHost`). */
class CallChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val ctx = activity.applicationContext
    private var channel: MethodChannel? = null
    private var waiting: Pair<() -> String, MethodChannel.Result>? = null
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
            keepScreenOn(false)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "permit" -> {
                val mic = call.argument<Boolean>("mic")!!
                val camera = call.argument<Boolean>("camera")!!
                if (camera && webcamOn()) return result.success("cameraBusy")
                if (missing(mic, camera) == null) return result.success("granted")
                // Bitir düğmeli bildirim görünsün diye bildirim izni de sorulur; verilmese de görüşülür.
                val ask = listOfNotNull(
                    Manifest.permission.RECORD_AUDIO.takeIf { mic },
                    Manifest.permission.CAMERA.takeIf { camera },
                    Manifest.permission.POST_NOTIFICATIONS.takeIf { Build.VERSION.SDK_INT >= 33 },
                ).filterNot(::granted)
                waiting?.second?.success("mic")
                waiting = { missing(mic, camera) ?: "granted" } to result
                activity.requestPermissions(ask.toTypedArray(), REQUEST)
            }
            "start" -> {
                val r = CallService.Request(call.argument("name")!!, call.argument("mic")!!, call.argument("camera")!!)
                when {
                    r.camera && webcamOn() -> result.error("cameraBusy", null, null)
                    CallService.start(ctx, r) -> {
                        keepScreenOn(call.argument("video")!!)
                        result.success(null)
                    }
                    else -> result.error("unavailable", null, null)
                }
            }
            "stop" -> {
                CallService.stop()
                keepScreenOn(false)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(code: Int) {
        if (code != REQUEST) return
        val (state, result) = waiting ?: return
        waiting = null
        result.success(state())
    }

    /** Verilmemiş izin: `mic` | `camera`; hepsi verildiyse null. */
    private fun missing(mic: Boolean, camera: Boolean) = when {
        mic && !granted(Manifest.permission.RECORD_AUDIO) -> "mic"
        camera && !granted(Manifest.permission.CAMERA) -> "camera"
        else -> null
    }

    /** "Telefonu kamera yap" açık; kamerayı aynı anda yalnız biri kullanır. */
    private fun webcamOn() =
        AgentService.state.value.core?.camera?.status?.value?.phase.let { it != null && it != CameraPhase.OFF }

    private fun keepScreenOn(on: Boolean) {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on) activity.window.addFlags(flag) else activity.window.clearFlags(flag)
    }

    private fun granted(permission: String) = ctx.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private companion object {
        const val NAME = "rc/call"
        const val REQUEST = 47808
    }
}
