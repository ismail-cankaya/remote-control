package io.rcontrol.mobile.agent

import android.content.Context
import android.media.MediaScannerConnection
import java.nio.file.Path

/**
 * Eklenen, silinen ya da adı değişen dosyaları medya veritabanına bildirir (Galeri ve diğer
 * uygulamalar güncel görsün). Silinmiş yolun taranması kaydı kaldırır.
 */
class MediaScanNotifier(private val ctx: Context) {
    fun scan(paths: List<Path>) {
        if (paths.isEmpty()) return
        MediaScannerConnection.scanFile(ctx, paths.map { it.toString() }.toTypedArray(), null, null)
    }
}
