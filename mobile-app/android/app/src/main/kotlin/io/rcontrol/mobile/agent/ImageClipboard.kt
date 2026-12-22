package io.rcontrol.mobile.agent

import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentResolver
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.os.SystemClock
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream

/**
 * Telefonun panosundaki görsel (ADR-0053). Pano dosyanın adresini taşır;
 * yapıştıran uygulamaya okuma iznini Android verir. Yalnız son görsel saklanır.
 */
class ImageClipboard(private val ctx: Context) {
    fun write(image: ByteArray) = synchronized(lock) {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(image, 0, image.size, o)
        val ext = when (o.outMimeType) {
            "image/png" -> "png"
            "image/jpeg" -> "jpg"
            else -> throw IllegalArgumentException("görsel açılamadı")
        }
        // Aynı görsel iki yoldan gelebilir: bu uygulamanın PC bağlantısı ve PC'nin bu telefona bağlantısı.
        val now = SystemClock.elapsedRealtime()
        val hash = image.contentHashCode()
        if (hash == lastHash && now - lastAt < REPEAT_MS) return@synchronized
        val dir = File(ctx.cacheDir, "clip").apply { mkdirs() }
        val file = File(dir, "pano-${System.currentTimeMillis()}.$ext")
        file.writeBytes(image)
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.view", file)
        ctx.getSystemService(ClipboardManager::class.java)
            .setPrimaryClip(ClipData.newUri(ctx.contentResolver, TextClipboard.OWN_LABEL, uri))
        dir.listFiles()?.filter { it != file }?.forEach { it.delete() }
        lastHash = hash
        lastAt = now
    }

    /** [image] null ve [sensitive] true: gizli işaretli, okunmadı. */
    class Content(val image: ByteArray?, val sensitive: Boolean = false)

    /**
     * Panodaki görsel; yalnız uygulama öndeyken okunur. PNG olduğu gibi, öbür türler düzeltilmiş
     * yönüyle JPEG (saydamsa PNG) olarak verilir.
     */
    fun read(): Content {
        val clip = ctx.getSystemService(ClipboardManager::class.java).primaryClip ?: return Content(null)
        if (TextClipboard.isSensitive(clip.description)) return Content(null, sensitive = true)
        val uri = (0 until clip.itemCount).firstNotNullOfOrNull { clip.getItemAt(it).uri } ?: return Content(null)
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return Content(null)
        val resolver = ctx.contentResolver
        if (resolver.getType(uri) == "image/png") {
            resolver.openInputStream(uri)?.use(::upToMax)?.let { return Content(it) }
        }
        val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(resolver, uri)) { d, info, _ ->
            d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            var n = 1
            while (info.size.width.toLong() / n * (info.size.height / n) > MAX_PIXELS) n++
            d.setTargetSampleSize(n)
        }
        val out = ByteArrayOutputStream()
        if (bitmap.hasAlpha()) bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        else bitmap.compress(Bitmap.CompressFormat.JPEG, 92, out)
        bitmap.recycle()
        return Content(out.toByteArray())
    }

    /** Sınırı aşıyorsa null (`readNBytes` Android 13 ister). */
    private fun upToMax(input: InputStream): ByteArray? {
        val out = ByteArrayOutputStream()
        val buf = ByteArray(64 shl 10)
        while (true) {
            val n = input.read(buf)
            if (n < 0) return out.toByteArray()
            out.write(buf, 0, n)
            if (out.size() > MAX) return null
        }
    }

    private companion object {
        const val MAX = 16 shl 20
        const val MAX_PIXELS = 24_000_000L
        const val REPEAT_MS = 30_000L
        val lock = Any()
        var lastHash = 0
        var lastAt = -REPEAT_MS
    }
}
