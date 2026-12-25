package io.rcontrol.agent.sync

import io.rcontrol.agent.backup.BackupRefused
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.agent.backup.PinnedHttp
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLConnection

/**
 * Eşitlenen klasörün bilgisayardaki yanı (protokol §9 "Klasör eşitleme"). Ağ hatası [IOException],
 * kalıcı ret [BackupRefused], arada değişen dosya [FileChanged].
 */
class SyncRemote(
    private val target: BackupTarget,
    address: Pair<String, Int>,
    connect: (URL) -> URLConnection = URL::openConnection,
) {
    @Serializable
    private class Listing(val files: List<SyncFile>)

    @Serializable
    private class Hash(val sha256: String)

    private val http = PinnedHttp(target, address, connect)
    private val json = Json { ignoreUnknownKeys = true }

    @Volatile
    private var current: HttpURLConnection? = null

    @Volatile
    private var cancelled = false

    fun cancel() {
        cancelled = true
        current?.disconnect()
    }

    fun list(): List<SyncFile> {
        val c = request("GET", "/files/sync", timeoutMs = 120_000)
        check(c.responseCode, null)
        return json.decodeFromString<Listing>(c.inputStream.use { it.readBytes() }.decodeToString()).files
    }

    fun hash(path: String): String {
        val c = request("GET", "/files/sync/hash", "rel" to path, timeoutMs = 15 * 60_000)
        if (c.responseCode == 404) throw FileChanged(path)
        check(c.responseCode, path)
        return json.decodeFromString<Hash>(c.inputStream.use { it.readBytes() }.decodeToString()).sha256
    }

    /** Dosya zaten yoksa iş bitmiştir. */
    fun trash(f: SyncFile) {
        val c = request("DELETE", "/files/sync", "rel" to f.path, "size" to "${f.size}", "modified" to "${f.modified}")
        if (c.responseCode != 404) check(c.responseCode, f.path)
    }

    /** Yükler; bilgisayardaki eski hâli ([old]) çöpe gider. Yeni dosyanın oradaki hâlini döner. */
    fun upload(path: String, f: SyncFile, old: SyncFile?, open: () -> InputStream, onProgress: (Long) -> Unit): Stamp {
        val q = listOf("rel" to path, "size" to "${f.size}", "modified" to "${f.modified}") +
            if (old == null) emptyList() else listOf("oldSize" to "${old.size}", "oldModified" to "${old.modified}")
        val head = request("HEAD", "/files/upload", *q.toTypedArray())
        check(head.responseCode, path)
        val done = head.getHeaderField("Upload-Offset")?.toLongOrNull() ?: throw IOException("Upload-Offset yok")
        val offset = if (done < f.size) done else 0
        val c = request("PUT", "/files/upload", *q.toTypedArray())
        c.doOutput = true
        c.setFixedLengthStreamingMode(f.size - offset)
        if (offset > 0) c.setRequestProperty("Content-Range", "bytes $offset-${f.size - 1}/${f.size}")
        open().use { input ->
            var skip = offset
            while (skip > 0) {
                val n = input.skip(skip)
                if (n <= 0) throw FileChanged(path)
                skip -= n
            }
            c.outputStream.use { out ->
                val buf = ByteArray(64 * 1024)
                var sent = offset
                while (sent < f.size) {
                    if (cancelled) throw IOException("durduruldu")
                    val n = input.read(buf, 0, minOf(buf.size.toLong(), f.size - sent).toInt())
                    if (n < 0) throw FileChanged(path)
                    out.write(buf, 0, n)
                    sent += n
                    onProgress(sent)
                }
            }
        }
        if (c.responseCode != 201) {
            check(c.responseCode, path)
            throw IOException("yükleme bitmedi")
        }
        return Stamp(
            c.getHeaderField("Existing-Size")?.toLongOrNull() ?: f.size,
            c.getHeaderField("Existing-Modified")?.toLongOrNull() ?: f.modified,
        )
    }

    /** [part]'a indirir; yarım kalmışsa sürdürür. Dosya listelendiği hâlinde değilse [FileChanged]. */
    fun download(f: SyncFile, part: File, onProgress: (Long) -> Unit) {
        val have = part.length().takeIf { it < f.size } ?: 0
        val sep = if (target.folder.endsWith("\\")) "" else "\\"
        val c = request("GET", "/files/download", "path" to target.folder + sep + f.path.replace('/', '\\'))
        if (have > 0) c.setRequestProperty("Range", "bytes=$have-")
        val status = c.responseCode
        if (status == 404 || status == 416) throw FileChanged(f.path)
        check(status, f.path)
        if (!matches(c.getHeaderField("ETag"), f)) {
            c.disconnect()
            throw FileChanged(f.path)
        }
        RandomAccessFile(part, "rw").use { out ->
            var at = if (status == 206) have else 0
            out.setLength(at)
            out.seek(at)
            c.inputStream.use { input ->
                val buf = ByteArray(64 * 1024)
                while (true) {
                    if (cancelled) throw IOException("durduruldu")
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    at += n
                    onProgress(at)
                }
            }
            if (at != f.size) throw IOException("indirme bitmedi")
            out.fd.sync()
        }
    }

    /** ETag boyu ve nanosaniye zamanı taşır (`"%x-%x"`). */
    private fun matches(tag: String?, f: SyncFile): Boolean {
        val (size, ns) = tag?.trim('"')?.split('-')?.takeIf { it.size == 2 } ?: return false
        return size.toLongOrNull(16) == f.size && ns.toLongOrNull(16)?.let { Math.floorDiv(it, 1_000_000L) } == f.modified
    }

    /** [path] null: klasörün kendisi. */
    private fun check(status: Int, path: String?) {
        when (status) {
            in 200..299 -> Unit
            401 -> throw BackupRefused("unpaired")
            403 -> throw BackupRefused(if (path == null) "forbidden" else "locked")
            404 -> throw BackupRefused("folder")
            409 -> throw FileChanged(path ?: "")
            413 -> throw BackupRefused("too_many")
            507 -> throw BackupRefused("no_space")
            429, 503 -> throw IOException("HTTP $status")
            else -> throw BackupRefused("refused")
        }
    }

    private fun request(method: String, endpoint: String, vararg query: Pair<String, String>, timeoutMs: Int = 30_000): HttpURLConnection {
        if (cancelled) throw IOException("durduruldu")
        val c = http.request(method, endpoint, "root" to target.folder, *query)
        c.readTimeout = timeoutMs
        current = c
        return c
    }
}
