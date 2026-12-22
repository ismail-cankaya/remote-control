package io.rcontrol.mobile.backup

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import io.rcontrol.agent.backup.BackupItem
import java.io.ByteArrayOutputStream
import java.io.FileNotFoundException

/** Telefondaki fotoğraflar (MediaStore); yeniden eskiye. Yalnız okur. */
class PhotoLibrary(private val ctx: Context) {
    private val images: Uri = MediaStore.Images.Media.EXTERNAL_CONTENT_URI

    fun photos(): List<BackupItem> {
        val out = mutableListOf<BackupItem>()
        val columns = arrayOf(
            MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_TAKEN, MediaStore.MediaColumns.DATE_MODIFIED,
        )
        ctx.contentResolver.query(images, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                val size = c.getLong(2)
                if (size <= 0) continue // yazılmakta olan kayıt
                val taken = c.getLong(3).takeIf { it > 0 } ?: (c.getLong(4) * 1000)
                if (taken <= 0) continue
                out += BackupItem(id, c.getString(1) ?: "$id.jpg", size, taken) { open(id) }
            }
        }
        return out.sortedByDescending { it.taken }
    }

    /** Asıl dosya: konum bilgisi silinmemiş hali (ACCESS_MEDIA_LOCATION verildiyse). */
    private fun open(id: Long): java.io.InputStream {
        val uri = ContentUris.withAppendedId(images, id)
        val source =
            if (granted(Manifest.permission.ACCESS_MEDIA_LOCATION)) MediaStore.setRequireOriginal(uri) else uri
        return ctx.contentResolver.openInputStream(source) ?: throw FileNotFoundException("$id")
    }

    /** Izgaradaki küçük resim (JPEG); okunamazsa null. */
    fun thumbnail(id: Long): ByteArray? = runCatching {
        val b = ctx.contentResolver.loadThumbnail(ContentUris.withAppendedId(images, id), Size(256, 256), null)
        ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray().also { b.recycle() }
    }.getOrNull()

    /** Bütün fotoğraflar ya da kullanıcının seçtikleri okunabiliyor mu. */
    fun allowed(): Boolean = when {
        Build.VERSION.SDK_INT >= 34 ->
            granted(Manifest.permission.READ_MEDIA_IMAGES) || granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> granted(Manifest.permission.READ_MEDIA_IMAGES)
        else -> granted(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun granted(p: String) = ctx.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    companion object {
        val PERMISSIONS: Array<String> = when {
            Build.VERSION.SDK_INT >= 34 -> arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
                Manifest.permission.ACCESS_MEDIA_LOCATION,
            )
            Build.VERSION.SDK_INT >= 33 ->
                arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.ACCESS_MEDIA_LOCATION)
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.ACCESS_MEDIA_LOCATION)
        }
    }
}
