package io.rcontrol.mobile

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.audio.PcAudioStatus
import io.rcontrol.agent.audio.PcAudioTarget
import io.rcontrol.mobile.PcAudioService.Center

/** Bilgisayarın sesini dinlemenin Flutter tarafı (rc_ui `PcAudioPlayer`, ADR-0047). */
class PcAudioChannel(private val activity: Activity) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/status").also { it.setStreamHandler(this) }
    }

    fun dispose() {
        onCancel(null)
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                askNotifications()
                Center.start(
                    activity.applicationContext,
                    call.argument<String>("deviceId")!!,
                    call.argument<String>("name")!!,
                    PcAudioTarget(
                        host = call.argument<String>("host")!!,
                        port = call.argument<Int>("port")!!,
                        fingerprint = call.argument<String>("fingerprint")!!,
                        token = call.argument<String>("token")!!,
                        lowQuality = call.argument<Boolean>("low") == true,
                    ),
                    (call.argument<Int>("bufferMs") ?: 120).coerceIn(20, 1000),
                )
                result.success(null)
            }
            "stop" -> {
                Center.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Durdur düğmeli bildirim görünsün; izin verilmezse ses yine çalar. */
    private fun askNotifications() {
        if (Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 47802)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val send = {
            val s = Center.status
            events.success(
                mapOf(
                    "deviceId" to Center.deviceId,
                    "status" to when (s) {
                        PcAudioStatus.Connecting -> "connecting"
                        PcAudioStatus.Playing -> "playing"
                        PcAudioStatus.Reconnecting -> "reconnecting"
                        PcAudioStatus.Stopped -> "stopped"
                        is PcAudioStatus.Failed -> "failed"
                    },
                    "code" to (s as? PcAudioStatus.Failed)?.code,
                ),
            )
        }
        Center.onChange = send
        send() // uygulama yeniden açıldıysa süren dinleme görünsün
    }

    override fun onCancel(arguments: Any?) {
        Center.onChange = null
    }

    private companion object {
        const val NAME = "rc/pcAudio"
    }
}
