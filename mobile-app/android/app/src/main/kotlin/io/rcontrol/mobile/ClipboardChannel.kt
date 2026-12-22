package io.rcontrol.mobile

import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.mobile.agent.TextClipboard

/**
 * Kumanda telefonken kendi panosu (rc_ui `LocalClipboard`, ADR-0038): `read {allowSensitive}` →
 * `{text, sensitive}` | `{empty}` | `{sensitive}`; `write {text, sensitive}` → `{notified}`
 * (Android 13+ kopyalamayı kendisi bildirir). Yalnız kullanıcı düğmeye basınca çağrılır.
 */
class ClipboardChannel(ctx: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val NAME = "rc/clipboard"

        fun register(messenger: BinaryMessenger, context: Context) {
            MethodChannel(messenger, NAME).setMethodCallHandler(ClipboardChannel(context))
        }
    }

    private val clipboard = TextClipboard(ctx)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "read" -> {
                    val c = clipboard.read(call.argument<Boolean>("allowSensitive") == true)
                    result.success(
                        when {
                            c.text != null -> mapOf("text" to c.text, "sensitive" to c.sensitive)
                            c.sensitive -> mapOf("sensitive" to true)
                            else -> mapOf("empty" to true)
                        },
                    )
                }
                "write" -> {
                    val text = call.argument<String>("text")
                    if (text.isNullOrEmpty()) return result.error("bad_args", "text gerekli", null)
                    clipboard.write(text, call.argument<Boolean>("sensitive") == true)
                    result.success(mapOf("notified" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)))
                }
                else -> result.notImplemented()
            }
        } catch (e: RuntimeException) {
            result.error("failed", e.javaClass.simpleName, null)
        }
    }
}
