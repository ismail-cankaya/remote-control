package io.rcontrol.mobile.agent

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.PersistableBundle

/** Telefonun panosundaki düz metin (ADR-0038). Metin günlüğe yazılmaz. */
class TextClipboard(ctx: Context) {
    private val cm = ctx.getSystemService(ClipboardManager::class.java)

    /** [text] null ve [sensitive] true: içerik hassas işaretli, okunmadı. */
    class Content(val text: String?, val sensitive: Boolean)

    /**
     * Yalnız uygulama öndeyken çalışır (Android 10+). İşarete tanımdan bakılır; metin ancak
     * gerekince okunur (Android 12+ metin okununca kullanıcıya haber verir).
     */
    fun read(allowSensitive: Boolean): Content {
        val d = cm.primaryClipDescription ?: return EMPTY
        if (!d.hasMimeType(ClipDescription.MIMETYPE_TEXT_PLAIN) && !d.hasMimeType(ClipDescription.MIMETYPE_TEXT_HTML)) return EMPTY
        if (isSensitive(d) && !allowSensitive) return Content(null, true)
        val clip = cm.primaryClip ?: return EMPTY
        // Pano iki okuma arasında değişmiş olabilir: işaret okunan içerikten alınır.
        val sensitive = isSensitive(clip.description)
        if (sensitive && !allowSensitive) return Content(null, true)
        val text = (0 until clip.itemCount).firstNotNullOfOrNull { clip.getItemAt(it).text?.toString()?.ifEmpty { null } }
        return if (text == null) EMPTY else Content(text, sensitive)
    }

    fun write(text: String, sensitive: Boolean) {
        val clip = ClipData.newPlainText("RemoteControl", text)
        if (sensitive) {
            clip.description.extras = PersistableBundle().apply { putBoolean(IS_SENSITIVE, true) }
        }
        cm.setPrimaryClip(clip)
    }

    private fun isSensitive(d: ClipDescription) = d.extras?.getBoolean(IS_SENSITIVE) == true

    private companion object {
        /** `ClipDescription.EXTRA_IS_SENSITIVE` (API 33); eski sürümler de aynı anahtarı taşır. */
        const val IS_SENSITIVE = "android.content.extra.IS_SENSITIVE"
        val EMPTY = Content(null, false)
    }
}
