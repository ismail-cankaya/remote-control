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
    private fun collection(video: Boolean): Uri =
        if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI

    /** [addedSince] (epoch ms) verilirse yalnız sonra eklenenler; [cameraOnly]: yalnız kamera klasörü. */
    fun items(videos: Boolean, addedSince: Long? = null, cameraOnly: Boolean = false): List<BackupItem> {
        val out = read(false, addedSince, cameraOnly)
        if (videos && videosAllowed()) out += read(true, addedSince, cameraOnly)
        return out.sortedByDescending { it.taken }
    }

    private fun read(video: Boolean, addedSince: Long?, cameraOnly: Boolean): MutableList<BackupItem> {
        val out = mutableListOf<BackupItem>()
        val columns = arrayOf(
            MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_TAKEN, MediaStore.MediaColumns.DATE_MODIFIED,
        )
        val where = mutableListOf<String>()
        val args = mutableListOf<String>()
        if (addedSince != null) {
            where += "${MediaStore.MediaColumns.DATE_ADDED} >= ?"
            args += "${addedSince / 1000}"
        }
        if (cameraOnly) {
            // Bazı telefonlar ekran görüntülerini de DCIM altında tutar.
            where += "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE 'DCIM/%'"
            where += "${MediaStore.MediaColumns.RELATIVE_PATH} NOT LIKE '%screenshot%'"
        }
        ctx.contentResolver.query(collection(video), columns, where.joinToString(" AND ").ifEmpty { null }, args.toTypedArray(), null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                val size = c.getLong(2)
                if (size <= 0) continue // yazılmakta olan kayıt
                val taken = c.getLong(3).takeIf { it > 0 } ?: (c.getLong(4) * 1000)
                if (taken <= 0) continue
                out += BackupItem(id, c.getString(1) ?: if (video) "$id.mp4" else "$id.jpg", size, taken, video) { open(id, video) }
            }
        }
        return out
    }

    /** Asıl dosya: konum bilgisi silinmemiş hali (ACCESS_MEDIA_LOCATION verildiyse). */
    private fun open(id: Long, video: Boolean): java.io.InputStream {
        val uri = ContentUris.withAppendedId(collection(video), id)
        val source =
            if (granted(Manifest.permission.ACCESS_MEDIA_LOCATION)) MediaStore.setRequireOriginal(uri) else uri
        return ctx.contentResolver.openInputStream(source) ?: throw FileNotFoundException("$id")
    }

    /** Izgaradaki küçük resim (JPEG); okunamazsa null. */
    fun thumbnail(id: Long, video: Boolean): ByteArray? = runCatching {
        val b = ctx.contentResolver.loadThumbnail(ContentUris.withAppendedId(collection(video), id), Size(256, 256), null)
        ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray().also { b.recycle() }
    }.getOrNull()

    /** Bütün fotoğraflar ya da kullanıcının seçtikleri okunabiliyor mu. */
    fun allowed(): Boolean = when {
        Build.VERSION.SDK_INT >= 34 ->
            granted(Manifest.permission.READ_MEDIA_IMAGES) || granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        Build.VERSION.SDK_INT >= 33 -> granted(Manifest.permission.READ_MEDIA_IMAGES)
        else -> granted(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    /** Sonradan çekilenler de okunabiliyor mu; "yalnız seçtiklerim" yetmez. */
    fun allowedAll(): Boolean = granted(
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_IMAGES else Manifest.permission.READ_EXTERNAL_STORAGE,
    )

    /** Videolar okunabiliyor mu ("yalnız seçtiklerim" izni seçilen videoları da verir). */
    fun videosAllowed(): Boolean = Build.VERSION.SDK_INT < 33 || granted(Manifest.permission.READ_MEDIA_VIDEO) ||
        (Build.VERSION.SDK_INT >= 34 && granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED))

    fun videosAllowedAll(): Boolean = Build.VERSION.SDK_INT < 33 || granted(Manifest.permission.READ_MEDIA_VIDEO)

    private fun granted(p: String) = ctx.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    companion object {
        /** Videolar yalnız kullanıcı açtığında istenir. */
        fun permissions(videos: Boolean): Array<String> =
            if (videos && Build.VERSION.SDK_INT >= 33) PERMISSIONS + Manifest.permission.READ_MEDIA_VIDEO else PERMISSIONS

        private val PERMISSIONS: Array<String> = when {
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
