package io.rcontrol.mobile.agent

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.BitmapFactory
import android.os.SystemClock
import androidx.core.content.FileProvider
import java.io.File

/**
 * Bilgisayardan gelen görseli telefonun panosuna koyar (ADR-0053). Pano dosyanın adresini taşır;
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

    private companion object {
        const val REPEAT_MS = 30_000L
        val lock = Any()
        var lastHash = 0
        var lastAt = -REPEAT_MS
    }
}
