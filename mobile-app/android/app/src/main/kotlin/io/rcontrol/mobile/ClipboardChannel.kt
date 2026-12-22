package io.rcontrol.mobile

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.mobile.agent.ImageClipboard
import io.rcontrol.mobile.agent.TextClipboard
import kotlin.concurrent.thread

/**
 * Kumanda telefonken kendi panosu (rc_ui `LocalClipboard`, ADR-0038): `read {allowSensitive}` →
 * `{text, sensitive}` | `{empty}` | `{sensitive}`; `write {text, sensitive}` → `{notified}`
 * (Android 13+ kopyalamayı kendisi bildirir); `writeImage {image}` (ADR-0053); `readImage` → `{png}` (PNG ya da JPEG) | `{empty}` | `{sensitive}`; `mark` → `{id, ageMs, kind}` | `{}` (içeriği okumaz).
 *
 * Panoya bakma zamanı gelince Dart'a `changed` gönderilir (ADR-0043): uygulama odağı aldığında ve
 * öndeyken kopyalandığında. Android 10+ odakta olmayan uygulamaya panoyu göstermez ve değişikliği
 * haber vermez; başka uygulamada kopyalanan metin bu yüzden uygulama öne gelince görülür.
 */
class ClipboardChannel(messenger: BinaryMessenger, ctx: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val NAME = "rc/clipboard"
    }

    private val clipboard = TextClipboard(ctx)
    private val images = ImageClipboard(ctx)
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
    private val stopListening = clipboard.listen { check() }

    /** Odak geldi: arada kopyalanmış olabilir. */
    fun check() = channel.invokeMethod("changed", null)

    fun dispose() {
        stopListening()
        channel.setMethodCallHandler(null)
    }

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
                "readImage" -> thread { // büyük fotoğrafı çevirmek sürer
                    val r = runCatching { images.read() }
                    main.post {
                        r.onSuccess {
                            result.success(
                                when {
                                    it.image != null -> mapOf("png" to it.image)
                                    it.sensitive -> mapOf("sensitive" to true)
                                    else -> mapOf("empty" to true)
                                },
                            )
                        }.onFailure { result.error("failed", it.javaClass.simpleName, null) }
                    }
                }
                "writeImage" -> {
                    val image = call.argument<ByteArray>("image") ?: return result.error("bad_args", "image gerekli", null)
                    images.write(image)
                    result.success(emptyMap<String, Any>())
                }
                "mark" -> result.success(
                    clipboard.copiedAt()?.let {
                        mapOf(
                            "id" to it.at.toString(), "ageMs" to (System.currentTimeMillis() - it.at).coerceAtLeast(0),
                            "kind" to if (it.image) "image" else "text",
                        )
                    } ?: emptyMap<String, Any>(),
                )
                else -> result.notImplemented()
            }
        } catch (e: RuntimeException) {
            result.error("failed", e.javaClass.simpleName, null)
        }
    }
}
