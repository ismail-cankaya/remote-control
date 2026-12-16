package io.rcontrol.mobile.agent

import android.content.Context
import android.os.Environment
import android.os.StatFs
import io.rcontrol.agent.device.AndroidMapping
import io.rcontrol.agent.fs.Root
import java.io.File

/**
 * `fs.roots` (ADR-0026): dahili depolama ve takılı SD kartlar (`drive`, boyutlarıyla),
 * İndirilenler, Belgeler, DCIM. Birim kökleri `getExternalFilesDirs`'ten çıkarılır
 * (`StorageVolume.directory` API 30+; minSdk 29).
 */
class StorageRoots(private val ctx: Context) {
    /** Takılı birimlerin kökleri; ilki dahili depolama. */
    fun volumes(): List<String> =
        ctx.getExternalFilesDirs(null).filterNotNull()
            .filter { Environment.getExternalStorageState(it) == Environment.MEDIA_MOUNTED }
            .mapNotNull { AndroidMapping.volumeRoot(it.absolutePath, ctx.packageName) }
            .distinct()

    fun roots(): List<Root> {
        val vols = volumes()
        val out = mutableListOf<Root>()
        vols.forEachIndexed { i, v ->
            val st = runCatching { StatFs(v) }.getOrNull()
            out += Root(
                path = v,
                label = if (i == 0) "Dahili depolama" else "SD kart${if (vols.size > 2) " $i" else ""}",
                kind = "drive",
                totalBytes = st?.totalBytes,
                freeBytes = st?.availableBytes,
            )
        }
        val primary = vols.firstOrNull() ?: return out
        fun add(dir: String, label: String, kind: String) {
            val f = File(primary, dir)
            if (f.isDirectory) out += Root(f.absolutePath, label, kind)
        }
        add(Environment.DIRECTORY_DOWNLOADS, "İndirilenler", "downloads")
        add(Environment.DIRECTORY_DOCUMENTS, "Belgeler", "documents")
        add(Environment.DIRECTORY_DCIM, "DCIM", "pictures")
        return out
    }

    /** §5.8: uygulamanın kendi klasörleri her birimde yasak. */
    fun forbidden(): List<java.nio.file.Path> =
        AndroidMapping.forbiddenDirs(ctx.packageName, ctx.dataDir.absolutePath, volumes()).map { java.nio.file.Path.of(it) }
}
