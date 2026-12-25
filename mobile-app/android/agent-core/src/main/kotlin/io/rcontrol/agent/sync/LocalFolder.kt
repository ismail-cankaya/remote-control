package io.rcontrol.agent.sync

import java.io.File
import java.io.IOException
import java.nio.file.FileAlreadyExistsException
import java.nio.file.Files
import java.security.MessageDigest
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Klasör yok ya da okunamıyor; eksik liste karşı yanda silme sanılırdı. */
class FolderUnreadable(path: String) : IOException(path)

/** Dosya listelendikten sonra değişmiş; dokunulmaz, sonraki eşitlemede bakılır. */
class FileChanged(path: String) : IOException(path)

/** Eşitlenen klasörün telefondaki yanı. Hiçbir dosya silinmez ya da ezilmez, çöpe taşınır. */
class LocalFolder(private val root: File, private val today: () -> LocalDate = LocalDate::now) {
    private val trash = File(root, SYNC_TRASH)
    private val parts = File(trash, ".parts")

    fun list(): List<SyncFile> {
        if (!root.isDirectory) throw FolderUnreadable(root.path)
        val out = mutableListOf<SyncFile>()
        fun walk(dir: File, rel: String) {
            for (f in dir.listFiles() ?: throw FolderUnreadable(dir.path)) {
                if (Files.isSymbolicLink(f.toPath()) || rel.isEmpty() && f.name.equals(SYNC_TRASH, ignoreCase = true)) continue
                if (f.isDirectory) walk(f, "$rel${f.name}/") else if (f.isFile) out += SyncFile(rel + f.name, f.length(), f.lastModified())
            }
        }
        walk(root, "")
        return out
    }

    /** Karşıdan gelen yol da denetlenir: kökün dışına çıkamaz. */
    fun file(path: String): File {
        val names = path.split('/')
        require(names.none { it.isEmpty() || it == "." || it == ".." || '\u0000' in it }) { "geçersiz yol" }
        require(!names[0].equals(SYNC_TRASH, ignoreCase = true)) { "geçersiz yol" }
        val f = File(root, path)
        // Araya konmuş bir bağ yazmayı başka yere götürmesin.
        var dir = f.parentFile
        while (dir != null && dir != root) {
            if (Files.isSymbolicLink(dir.toPath())) throw FolderUnreadable(dir.path)
            dir = dir.parentFile
        }
        return f
    }

    fun stamp(path: String): Stamp? = file(path).takeIf { it.isFile }?.let { Stamp(it.length(), it.lastModified()) }

    fun freeSpace(): Long = root.usableSpace

    fun hash(path: String): String = file(path).inputStream().use { input ->
        val sum = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(64 * 1024)
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            sum.update(buf, 0, n)
        }
        sum.digest().joinToString("") { "%02x".format(it) }
    }

    /** İnen dosyanın yarımı; başka bir sürümün yarımı başka addadır. */
    fun part(f: SyncFile): File {
        if (!parts.isDirectory && !parts.mkdirs()) throw FolderUnreadable(parts.path)
        File(trash, ".nomedia").createNewFile() // çöp galeride görünmesin
        val id = MessageDigest.getInstance("SHA-256").digest("${syncKey(f.path)}|${f.size}|${f.modified}".encodeToByteArray())
        return File(parts, id.take(16).joinToString("") { "%02x".format(it) } + ".rcpart")
    }

    /** İnen dosyayı yerine koyar; [old] varsa ve hâlâ aynıysa çöpe gider. Diskteki hâlini döner. */
    fun place(part: File, f: SyncFile, path: String, old: SyncFile?): Stamp {
        part.setLastModified(f.modified)
        val to = file(path)
        if (old != null && stamp(path) != null) moveToTrash(path, old.stamp)
        to.parentFile!!.mkdirs()
        try {
            Files.move(part.toPath(), to.toPath()) // var olanın üstüne yazmaz
        } catch (_: FileAlreadyExistsException) {
            throw FileChanged(path)
        }
        return Stamp(to.length(), to.lastModified())
    }

    fun trash(path: String, known: Stamp) {
        moveToTrash(path, known)
        var dir = file(path).parentFile
        while (dir != null && dir != root && dir.delete()) dir = dir.parentFile // dolu klasör silinmez
    }

    private fun moveToTrash(path: String, known: Stamp) {
        if (stamp(path) != known) throw FileChanged(path)
        val at = File(File(trash, today().toString()), path)
        at.parentFile!!.mkdirs()
        File(trash, ".nomedia").createNewFile()
        moveFree(file(path), at) { n -> File(at.parentFile, "${at.nameWithoutExtension} ($n)${at.extension.let { if (it.isEmpty()) "" else ".$it" }}") }
    }

    /** Çakışan dosyayı yeni adına taşır ve yeni yolunu döner. */
    fun setAside(path: String, known: Stamp, stamp: String): String {
        if (stamp(path) != known) throw FileChanged(path)
        for (n in 0..999) {
            val to = conflictPath(path, stamp, n)
            try {
                Files.move(file(path).toPath(), file(to).toPath())
                return to
            } catch (_: FileAlreadyExistsException) {
                continue
            }
        }
        throw FileChanged(path)
    }

    private fun moveFree(from: File, first: File, next: (Int) -> File) {
        for (n in 0..999) {
            try {
                Files.move(from.toPath(), (if (n == 0) first else next(n)).toPath())
                return
            } catch (_: FileAlreadyExistsException) {
                continue
            }
        }
        throw FileAlreadyExistsException(first.path)
    }

    /** Çöpte [SYNC_KEEP_DAYS] günden eski günleri ve unutulmuş yarımları kalıcı siler. */
    fun purge() {
        for (d in trash.listFiles().orEmpty()) {
            val day = runCatching { LocalDate.parse(d.name) }.getOrNull() ?: continue
            if (d.isDirectory && !Files.isSymbolicLink(d.toPath()) && ChronoUnit.DAYS.between(day, today()) > SYNC_KEEP_DAYS) deleteTree(d)
        }
        val limit = System.currentTimeMillis() - 7 * 24 * 3600_000L
        for (p in parts.listFiles().orEmpty()) if (p.lastModified() < limit) p.delete()
    }

    private fun deleteTree(f: File) {
        if (!Files.isSymbolicLink(f.toPath())) f.listFiles()?.forEach(::deleteTree)
        f.delete()
    }
}

const val SYNC_KEEP_DAYS = 30L
