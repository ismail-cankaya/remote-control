package io.rcontrol.mobile.camera

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.camera.CameraConfig
import io.rcontrol.agent.camera.CameraResolution
import io.rcontrol.agent.camera.CameraStatus
import io.rcontrol.agent.camera.Facing
import io.rcontrol.agent.server.RpcException
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.call.CallService
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Telefonu kamera yapma ekranının Flutter ↔ Kotlin köprüsü (mobile-app `PhoneCamera`). */
class CameraChannel(private val activity: Activity) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val ctx = activity.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null
    private var watch: Job? = null

    /** Kamera izni sorusunun yanıtını bekleyen başlatma. */
    private var waiting: Pair<CameraService.Request, MethodChannel.Result>? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/status").also { it.setStreamHandler(this) }
    }

    fun dispose() {
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
        waiting = null
        scope.cancel()
    }

    private fun camera() = AgentService.state.value.core?.camera

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                // Sayfayı uygulama kapatır; bu, süren sayfadaki son dokunuş içindir.
                if (AgentService.lock(ctx).closed("camera")) return result.success("failed")
                if (CallService.usesCamera) return result.success("call")
                val r = CameraService.Request(call.argument("clientId")!!, call.argument("name")!!, config(call))
                // Durdur düğmeli bildirim görünsün diye bildirim izni de sorulur; verilmese de kamera çalışır.
                val ask = listOfNotNull(
                    Manifest.permission.CAMERA,
                    Manifest.permission.POST_NOTIFICATIONS.takeIf { Build.VERSION.SDK_INT >= 33 },
                ).filterNot(::granted)
                if (ask.isEmpty()) return start(r, result)
                waiting?.second?.success("permission")
                waiting = r to result
                activity.requestPermissions(ask.toTypedArray(), REQUEST)
            }
            "configure" -> scope.launch {
                try {
                    withContext(Dispatchers.Default) { 
                        camera()?.configure(
                            call.argument<String>("facing")?.let(Facing::parse),
                            call.argument<String>("resolution")?.let(CameraResolution::parse),
                            call.argument<Int>("rotation"),
                        )
                    }
                    result.success(null)
                } catch (e: RpcException) {
                    result.error(e.code, e.message, null)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    result.error("internal", "Kamera ayarı değiştirilemedi (${e.javaClass.simpleName})", null)
                }
            }
            "stop" -> scope.launch {
                withContext(Dispatchers.Default) { camera()?.disable() }
                result.success(null)
            }
            "openSettings" -> {
                activity.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}")),
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(code: Int) {
        if (code != REQUEST) return
        val (r, result) = waiting ?: return
        waiting = null
        if (granted(Manifest.permission.CAMERA)) start(r, result) else result.success("permission")
    }

    /** Sonuç: `ok` | `permission` | `failed` | `call` (kamera görüşmede). */
    private fun start(r: CameraService.Request, result: MethodChannel.Result) = result.success(
        when {
            CallService.usesCamera -> "call" // izin sorulurken görüşme başladı
            CameraService.start(ctx, r) -> "ok"
            else -> "failed"
        },
    )

    private fun granted(permission: String) = ctx.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun config(call: MethodCall) = CameraConfig(
        Facing.parse(call.argument("facing")!!)!!,
        CameraResolution.parse(call.argument("resolution")!!)!!,
        call.argument<Int>("rotation")!!,
    )

    @OptIn(ExperimentalCoroutinesApi::class)
    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        watch?.cancel()
        watch = scope.launch {
            AgentService.state.map { it.core?.camera }.distinctUntilChanged()
                .flatMapLatest { c -> c?.status?.map { c.facings() to it } ?: flowOf(emptySet<Facing>() to CameraStatus()) }
                .collect { (facings, s) ->
                    sink.success(
                        mapOf(
                            "facings" to facings.map { it.wire },
                            "phase" to s.phase.wire,
                            "clientId" to s.clientId,
                            "facing" to s.config.facing.wire,
                            "resolution" to s.config.resolution.wire,
                            "rotation" to s.config.rotation,
                            "ended" to s.ended,
                        ),
                    )
                }
        }
    }

    override fun onCancel(arguments: Any?) {
        watch?.cancel()
        watch = null
    }

    private companion object {
        const val NAME = "rc/camera"
        const val REQUEST = 47805
    }
}
