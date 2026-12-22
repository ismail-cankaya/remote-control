package io.rcontrol.mobile.share

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.rcontrol.agent.backup.BackupItem
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.ConcurrentHashMap

/** Başka uygulamanın paylaştığı dosyaları okur (ADR-0052). */
class SharedFiles(private val ctx: Context) {
    private val resolver: ContentResolver = ctx.contentResolver

    /** Kaynağın verdiği ad; uzantısı yoksa türünden eklenir. */
    fun name(uri: Uri): String {
        val given = info(uri)?.first ?: uri.lastPathSegment?.substringAfterLast('/')
        val name = given?.takeIf { it.isNotBlank() } ?: "dosya"
        if (name.substringAfterLast('.', "").length in 1..10) return name
        val ext = resolver.getType(uri)?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
        return if (ext == null) name else "$name.$ext"
    }

    /**
     * Gönderilecek dosya. Boyutu kesin bilinmeyen kaynak (akış) önce geçici kopyaya alınır:
     * eksik ya da fazla boyut dosyayı bozar.
     */
    fun item(uri: Uri): BackupItem {
        val name = name(uri)
        val modified = info(uri)?.second ?: seen.getOrPut(uri) { System.currentTimeMillis() }
        val size = resolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: AssetFileDescriptor.UNKNOWN_LENGTH
        if (size != AssetFileDescriptor.UNKNOWN_LENGTH) return BackupItem(0, name, size, modified) { open(uri) }
        val copy = File.createTempFile("share", null, dir(ctx).apply { mkdirs() })
        open(uri).use { from -> copy.outputStream().use { from.copyTo(it) } }
        return BackupItem(0, name, copy.length(), modified) { copy.inputStream() }
    }

    private fun open(uri: Uri) = resolver.openInputStream(uri) ?: throw FileNotFoundException()

    /** Ad ve değişiklik zamanı; kaynak vermiyorsa null. */
    private fun info(uri: Uri): Pair<String?, Long?>? = runCatching {
        resolver.query(uri, null, null, null, null)?.use { c ->
            if (!c.moveToFirst()) return@use null
            val name = c.column(OpenableColumns.DISPLAY_NAME)?.let(c::getString)
            val ms = c.column(DocumentsContract.Document.COLUMN_LAST_MODIFIED)?.let(c::getLong)
                ?: c.column(MediaStore.MediaColumns.DATE_MODIFIED)?.let { c.getLong(it) * 1000 }
            name to ms?.takeIf { it > 0 }
        }
    }.getOrNull()

    private fun Cursor.column(name: String) = getColumnIndex(name).takeIf { it >= 0 && !isNull(it) }

    companion object {
        /** Zamanı bilinmeyenler: yeniden denenince aynı dosya sayılıp ikinci kez gönderilmesin. */
        private val seen = ConcurrentHashMap<Uri, Long>()

        /**
         * Paylaşılan dosyalar. Yalnız `content://` alınır ve bu uygulamanın kendi içeriği alınmaz:
         * başka uygulama buradan özel dosyalarımızı göndertemesin.
         */
        fun of(ctx: Context, intent: Intent): List<Uri> {
            @Suppress("DEPRECATION")
            val all: List<Uri?> = when (intent.action) {
                Intent.ACTION_SEND -> listOf(
                    if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                    else intent.getParcelableExtra(Intent.EXTRA_STREAM),
                )
                Intent.ACTION_SEND_MULTIPLE ->
                    if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
                    else intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
                else -> emptyList()
            }
            return all.filterNotNull().distinct().filter {
                it.scheme == ContentResolver.SCHEME_CONTENT && it.authority?.substringAfterLast('@')?.startsWith(ctx.packageName) == false
            }
        }

        fun clean(ctx: Context) {
            dir(ctx).deleteRecursively()
        }

        private fun dir(ctx: Context) = File(ctx.cacheDir, "share")
    }
}
