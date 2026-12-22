package io.rcontrol.mobile

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.audio.PcAudioStatus
import io.rcontrol.agent.audio.PcAudioTarget

/** Bilgisayarın sesini dinlemenin Flutter tarafı (rc_ui `PcAudioPlayer`, ADR-0047). */
class PcAudioChannel(private val context: Context) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null
    private var sink: EventChannel.EventSink? = null
    private var player: PcAudioPlayer? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/status").also { it.setStreamHandler(this) }
    }

    fun dispose() {
        stop()
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
    }

    /** Uygulama arka plana geçince dinleme biter. */
    fun stop() {
        player?.stop()
        player = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val target = PcAudioTarget(
                    host = call.argument<String>("host")!!,
                    port = call.argument<Int>("port")!!,
                    fingerprint = call.argument<String>("fingerprint")!!,
                    token = call.argument<String>("token")!!,
                )
                stop()
                lateinit var p: PcAudioPlayer
                p = PcAudioPlayer(context, target) { s ->
                    main.post { if (player === p) send(s) }
                }
                player = p
                p.start()
                result.success(null)
            }
            "stop" -> {
                stop()
                send(PcAudioStatus.Stopped)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun send(s: PcAudioStatus) {
        sink?.success(
            when (s) {
                PcAudioStatus.Connecting -> mapOf("status" to "connecting")
                PcAudioStatus.Playing -> mapOf("status" to "playing")
                PcAudioStatus.Reconnecting -> mapOf("status" to "reconnecting")
                PcAudioStatus.Stopped -> mapOf("status" to "stopped")
                is PcAudioStatus.Failed -> mapOf("status" to "failed", "code" to s.code)
            },
        )
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private companion object {
        const val NAME = "rc/pcAudio"
    }
}
