package io.rcontrol.mobile

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.Display
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Oyun kolunun telefon tarafı (rc_ui `PadDevice`, ADR-0040): titreşim, ekranın açık kalması ve
 * hareket algılayıcısı. Algılayıcı yalnız `rc/gamepad/motion` dinlenirken çalışır; olay
 * `[tür, x, y, z, dönüş]`: tür 0 yerçekimi, 1 jiroskop; dönüş `Display.getRotation`.
 */
class GamepadChannel(private val activity: Activity) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    SensorEventListener {
    companion object {
        const val NAME = "rc/gamepad"

        /** Ajan süren titreşimi yineler; haber kesilirse titreşim kendiliğinden biter. */
        const val VIBRATE_MS = 1000L
    }

    private val sensors = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val vibrator: Vibrator =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (activity.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            activity.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
    private var sink: EventChannel.EventSink? = null
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/motion").also { it.setStreamHandler(this) }
    }

    fun dispose() {
        onCancel(null)
        vibrator.cancel()
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
    }

    private fun up(): Sensor? =
        sensors.getDefaultSensor(Sensor.TYPE_GRAVITY) ?: sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)

    private fun gyro(): Sensor? = sensors.getDefaultSensor(Sensor.TYPE_GYROSCOPE)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "hasMotion" ->
                    result.success(up() != null && (call.argument<Boolean>("gyro") != true || gyro() != null))
                "vibrate" -> {
                    vibrate(call.argument<Int>("large") ?: 0, call.argument<Int>("small") ?: 0)
                    result.success(null)
                }
                "keepScreenOn" -> {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.argument<Boolean>("on") == true) {
                        activity.window.addFlags(flag)
                    } else {
                        activity.window.clearFlags(flag)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: RuntimeException) {
            result.error("failed", e.javaClass.simpleName, null)
        }
    }

    /** Telefonda tek motor vardır: güçlü motor olduğu gibi, zayıf motor yarı güçte hissedilir. */
    private fun vibrate(large: Int, small: Int) {
        val level = maxOf(large, small / 2).coerceIn(0, 255)
        if (level == 0) return vibrator.cancel()
        vibrator.vibrate(
            VibrationEffect.createOneShot(
                VIBRATE_MS,
                if (vibrator.hasAmplitudeControl()) level else VibrationEffect.DEFAULT_AMPLITUDE,
            ),
        )
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        onCancel(null)
        this.sink = sink
        up()?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
        if ((arguments as? Map<*, *>)?.get("gyro") == true) {
            gyro()?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
        }
    }

    override fun onCancel(arguments: Any?) {
        sensors.unregisterListener(this)
        sink = null
    }

    @Suppress("DEPRECATION")
    private fun display(): Display? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) activity.display else activity.windowManager.defaultDisplay

    override fun onSensorChanged(e: SensorEvent) {
        sink?.success(
            listOf(
                if (e.sensor.type == Sensor.TYPE_GYROSCOPE) 1 else 0,
                e.values[0].toDouble(),
                e.values[1].toDouble(),
                e.values[2].toDouble(),
                display()?.rotation ?: 0,
            ),
        )
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
