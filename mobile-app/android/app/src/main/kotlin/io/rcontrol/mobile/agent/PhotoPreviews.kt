package io.rcontrol.mobile.agent

import android.graphics.Bitmap
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.util.Log
import io.rcontrol.agent.transfer.Preview
import io.rcontrol.agent.transfer.PreviewMaker
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.file.Path

/** Fotoğrafı doğrudan küçük boyda açar; döndürmeyi [ImageDecoder] uygular (ADR-0104). */
object PhotoPreviews : PreviewMaker {
    override fun make(file: Path, max: Int): Preview? {
        var width = 0
        var height = 0
        return try {
            val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(file.toFile())) { d, info, _ ->
                width = info.size.width
                height = info.size.height
                val long = maxOf(width, height)
                if (long > max) d.setTargetSize(maxOf(1, width * max / long), maxOf(1, height * max / long))
                d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                d.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
            }
            try {
                // Saydam resim JPEG'e sığmaz: küçük hali yanlış görünürdü.
                if (bitmap.hasAlpha()) return null
                val out = ByteArrayOutputStream()
                if (bitmap.compress(Bitmap.CompressFormat.JPEG, 80, out)) Preview(out.toByteArray(), width, height) else null
            } finally {
                bitmap.recycle()
            }
        } catch (e: IOException) {
            Log.i("PhotoPreviews", "açılamadı: ${e.javaClass.simpleName}")
            null
        } catch (e: OutOfMemoryError) {
            Log.w("PhotoPreviews", "bellek yetmedi")
            null
        }
    }
}
