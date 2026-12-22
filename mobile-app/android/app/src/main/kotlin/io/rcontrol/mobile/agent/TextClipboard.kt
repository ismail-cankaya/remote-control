package io.rcontrol.mobile.agent

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.PersistableBundle
import android.os.SystemClock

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

    /**
     * Panodaki metin ya da görselin kopyalandığı an (epoch ms); yoksa ya da onu biz yazdıysak null. Yalnız
     * tanıma bakar: Android metnin okunduğunu haber vermez.
     */
    fun copiedAt(): Copied? {
        val d = cm.primaryClipDescription ?: return null
        val text = d.hasMimeType(ClipDescription.MIMETYPE_TEXT_PLAIN) || d.hasMimeType(ClipDescription.MIMETYPE_TEXT_HTML)
        if (!text && !d.hasMimeType("image/*")) return null
        return if (d.label == OWN_LABEL) null else Copied(d.timestamp, image = !text)
    }

    /** [image]: metin değil görsel (ADR-0053). */
    class Copied(val at: Long, val image: Boolean)

    /** Pano değişince [f]; Android yalnız uygulama odaktayken çağırır. Dönen işlev dinlemeyi bitirir. */
    fun listen(f: () -> Unit): () -> Unit {
        val l = ClipboardManager.OnPrimaryClipChangedListener(f)
        cm.addPrimaryClipChangedListener(l)
        return { cm.removePrimaryClipChangedListener(l) }
    }

    /**
     * PC'de kopyalanan metin telefona iki yoldan gelebilir (bu uygulamanın PC bağlantısı ve PC'nin
     * bu telefona bağlantısı); ikincisi yazılmaz.
     */
    fun write(text: String, sensitive: Boolean) = synchronized(lock) {
        val now = SystemClock.elapsedRealtime()
        if (text == lastText && now - lastAt < REPEAT_MS) return@synchronized
        val clip = ClipData.newPlainText(OWN_LABEL, text)
        if (sensitive) {
            clip.description.extras = PersistableBundle().apply { putBoolean(IS_SENSITIVE, true) }
        }
        cm.setPrimaryClip(clip)
        lastText = text
        lastAt = now
    }

    companion object {
        /** Bizim yazdığımız içeriğin etiketi; yeni kopyalama sayılmaz. */
        internal const val OWN_LABEL = "RemoteControl"
        private const val REPEAT_MS = 5_000L
        private val lock = Any()
        private var lastText: String? = null
        private var lastAt = 0L

        /** `ClipDescription.EXTRA_IS_SENSITIVE` (API 33); eski sürümler de aynı anahtarı taşır. */
        private const val IS_SENSITIVE = "android.content.extra.IS_SENSITIVE"
        private val EMPTY = Content(null, false)

        internal fun isSensitive(d: ClipDescription) = d.extras?.getBoolean(IS_SENSITIVE) == true
    }
}
