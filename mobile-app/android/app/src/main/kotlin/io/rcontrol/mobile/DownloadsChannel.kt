package io.rcontrol.mobile

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/**
 * İndirilen dosyayı MediaStore.Downloads içine `Download/RemoteControl/` altına
 * akışla kopyalar (Android 10+, depolama izni gerekmez). Aynı ad varsa
 * `ad (1).uzantı` seçilir (Dart `uniqueFileName` ile aynı kural).
 */
class DownloadsChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val NAME = "io.rcontrol.mobile/downloads"
        const val DIR = "Download/RemoteControl/"

        fun register(messenger: BinaryMessenger, context: Context) {
            MethodChannel(messenger, NAME).setMethodCallHandler(DownloadsChannel(context))
        }
    }

    private val main = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveToDownloads" -> {
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                if (path == null || name == null) {
                    result.error("bad_args", "path ve name gerekli", null)
                    return
                }
                val dir = call.argument<String>("dir")?.let { "$it/" } ?: DIR
                inBackground(result) { save(File(path), name, dir) }
            }
            "newFolder" -> {
                val name = call.argument<String>("name")
                if (name == null) {
                    result.error("bad_args", "name gerekli", null)
                    return
                }
                inBackground(result) { newFolder(name) }
            }
            "openFile" -> result.success(call.argument<String>("path")?.let { open(File(it)) } ?: false)
            else -> result.notImplemented()
        }
    }

    /** Büyük dosyalar ana iş parçacığını kilitlemesin. */
    private fun inBackground(result: MethodChannel.Result, work: () -> String) {
        Thread {
            try {
                val saved = work()
                main.post { result.success(saved) }
            } catch (e: Exception) {
                main.post { result.error("save_failed", e.message, null) }
            }
        }.start()
    }

    /** `Download/RemoteControl/` altında boş bir klasör adı ayırır (ADR-0057). */
    private fun newFolder(name: String): String {
        @Suppress("DEPRECATION") // yalnız "var mı" ve oluşturma; dosyalar MediaStore ile yazılır
        val root = File(Environment.getExternalStorageDirectory(), DIR)
        var free = name
        var i = 1
        while (File(root, free).exists() || hasFiles("$DIR$free/")) free = "$name (${i++})"
        // Android 10'da başarısız olabilir; klasör ilk dosyayla oluşur.
        File(root, free).mkdirs()
        return DIR + free
    }

    private fun hasFiles(dir: String): Boolean {
        val like = dir.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        return context.contentResolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Downloads._ID),
            "${MediaStore.Downloads.RELATIVE_PATH} LIKE ? ESCAPE '\\'",
            arrayOf(like),
            null,
        )?.use { it.count > 0 } ?: false
    }

    /** Önbellekteki dosyayı varsayılan uygulamada, yalnız okuma izniyle açar (ADR-0045). */
    private fun open(file: File): Boolean {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.view", file)
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase())
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type ?: "application/octet-stream")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            context.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun save(src: File, name: String, dir: String): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, freeName(name, dir))
            put(MediaStore.Downloads.RELATIVE_PATH, dir)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("İndirilenler kaydı oluşturulamadı")
        try {
            val out = resolver.openOutputStream(uri) ?: throw IOException("Dosya açılamadı")
            out.use { o -> src.inputStream().use { it.copyTo(o, 1 shl 16) } }
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        // MediaStore başka uygulamanın aynı adlı dosyası için adı kendisi değiştirmiş olabilir.
        return dir + (displayName(uri) ?: name)
    }

    private fun displayName(uri: Uri): String? =
        context.contentResolver.query(uri, arrayOf(MediaStore.Downloads.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }

    private fun exists(name: String, dir: String): Boolean =
        context.contentResolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Downloads._ID),
            "${MediaStore.Downloads.RELATIVE_PATH}=? AND ${MediaStore.Downloads.DISPLAY_NAME}=?",
            arrayOf(dir, name),
            null,
        )?.use { it.count > 0 } ?: false

    private fun freeName(name: String, dir: String): String {
        if (!exists(name, dir)) return name
        val dot = name.lastIndexOf('.')
        val base = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var i = 1
        while (true) {
            val candidate = "$base ($i)$ext"
            if (!exists(candidate, dir)) return candidate
            i++
        }
    }
}
