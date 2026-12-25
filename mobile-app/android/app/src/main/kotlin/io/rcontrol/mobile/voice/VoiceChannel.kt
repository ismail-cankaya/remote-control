package io.rcontrol.mobile.voice

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Sesli komutun konuşma tanıması (ADR-0098; Dart `ChannelSpeechInput`). Android'in kendi hizmeti
 * kullanılır; telefonda çalışan tanıma varsa önce o. Ses kaydedilmez ve eşleşmiş cihaza gitmez,
 * yalnız yazıya çevrilen cümle Dart'a verilir. Bütün çağrılar ana iş parçacığındadır.
 */
class VoiceChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var recognizer: SpeechRecognizer? = null
    private var waiting: String? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "rc/voice").also { it.setMethodCallHandler(this) }
    }

    fun dispose() {
        stop()
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                stop()
                val locale = call.arguments as String
                if (granted()) {
                    listen(locale, local = true)
                } else {
                    waiting = locale
                    activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
                }
                result.success(null)
            }
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(code: Int) {
        if (code != REQUEST) return
        val locale = waiting ?: return
        waiting = null
        if (granted()) listen(locale, local = true) else fail("permission")
    }

    private fun granted() =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun stop() {
        waiting = null
        recognizer?.destroy()
        recognizer = null
    }

    private fun fail(problem: String) {
        stop()
        channel?.invokeMethod("error", problem)
    }

    private fun listen(locale: String, local: Boolean) {
        val onDevice = local && Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        if (!onDevice && !SpeechRecognizer.isRecognitionAvailable(activity)) return fail("unavailable")
        val r = try {
            if (onDevice) {
                SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            } else {
                SpeechRecognizer.createSpeechRecognizer(activity)
            }
        } catch (_: UnsupportedOperationException) {
            return fail("unavailable")
        }
        recognizer = r
        r.setRecognitionListener(Listener(r, locale, onDevice))
        r.startListening(
            Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5),
        )
    }

    private inner class Listener(
        private val mine: SpeechRecognizer,
        private val locale: String,
        private val onDevice: Boolean,
    ) : RecognitionListener {
        private fun texts(b: Bundle?): List<String> =
            b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty().filter { it.isNotBlank() }

        override fun onPartialResults(partialResults: Bundle?) {
            if (recognizer !== mine) return
            texts(partialResults).firstOrNull()?.let { channel?.invokeMethod("partial", it) }
        }

        override fun onResults(results: Bundle?) {
            if (recognizer !== mine) return
            val texts = texts(results)
            if (texts.isEmpty()) return fail("noMatch")
            stop()
            channel?.invokeMethod("done", texts)
        }

        override fun onError(error: Int) {
            if (recognizer !== mine) return // durdurulmuş dinlemenin geç gelen hatası
            val problem = speechProblem(error)
            if (onDevice && problem in RETRY_ONLINE) {
                stop()
                listen(locale, local = false)
            } else {
                fail(problem)
            }
        }

        override fun onReadyForSpeech(params: Bundle?) = Unit
        override fun onBeginningOfSpeech() = Unit
        override fun onRmsChanged(rmsdB: Float) = Unit
        override fun onBufferReceived(buffer: ByteArray?) = Unit
        override fun onEndOfSpeech() = Unit
        override fun onEvent(eventType: Int, params: Bundle?) = Unit
    }

    private companion object {
        const val REQUEST = 47816

        /** Telefonda çalışan tanıma bu dili bilmiyorsa ya da kurulu değilse öteki hizmet denenir. */
        val RETRY_ONLINE = setOf("language", "unavailable")
    }
}

/** `SpeechRecognizer.ERROR_*` → Dart `SpeechProblem` adı. */
internal fun speechProblem(error: Int): String = when (error) {
    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "noMatch"
    SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT, SpeechRecognizer.ERROR_SERVER -> "network"
    SpeechRecognizer.ERROR_RECOGNIZER_BUSY, SpeechRecognizer.ERROR_AUDIO -> "busy"
    12, 13 -> "language" // ERROR_LANGUAGE_NOT_SUPPORTED, ERROR_LANGUAGE_UNAVAILABLE (API 31)
    11 -> "unavailable" // ERROR_SERVER_DISCONNECTED (API 31)
    else -> "other"
}
