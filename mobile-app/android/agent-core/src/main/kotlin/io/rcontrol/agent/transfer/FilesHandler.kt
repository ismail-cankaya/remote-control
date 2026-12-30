package io.rcontrol.agent.transfer

import io.ktor.http.ContentType
import io.ktor.http.Headers
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.OutgoingContent
import io.ktor.server.application.ApplicationCall
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.header
import io.ktor.server.response.respond
import io.ktor.server.response.respondBytes
import io.ktor.server.response.respondText
import io.ktor.server.routing.Route
import io.ktor.server.routing.get
import io.ktor.server.routing.head
import io.ktor.server.routing.put
import io.ktor.server.routing.route
import io.ktor.utils.io.ByteWriteChannel
import io.ktor.utils.io.readAvailable
import io.ktor.utils.io.writeFully
import io.rcontrol.agent.fs.FsOps
import io.rcontrol.agent.pairing.PairedStore
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.HttpRoutes
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.job
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.nio.file.FileAlreadyExistsException
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.NoSuchFileException
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.nio.file.StandardOpenOption
import java.nio.file.attribute.BasicFileAttributes
import java.time.Duration
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/** Süren bir aktarım boyunca cihazı uyanık tutar (Task 9: CPU/Wi-Fi kilidi). */
interface ActivityTracker {
    fun begin(): AutoCloseable
}

/** Fotoğrafın küçük hali (JPEG) ve asıl boyu; döndürme uygulanmıştır. */
class Preview(val jpeg: ByteArray, val width: Int, val height: Int)

/** Fotoğrafı uzun kenarı en çok `max` olacak biçimde küçültür (ADR-0104). */
fun interface PreviewMaker {
    /** Açılamıyorsa ya da saydamsa null. */
    fun make(file: Path, max: Int): Preview?
}

/**
 * `/files` uç noktaları (protocol/README.md §9, ADR-0022) — Go `transfer.Handler` ile aynı
 * davranış: Range/If-Range/ETag indirme, `.rcpart` ile devam ettirilebilir yükleme, kumanda
 * başına en fazla [maxPerClient] süren aktarım (fazlası 429). Yarım dosya hedefin yanında
 * gizli `.<ad>.rcpart`'tır (medya taraması ve listeler görmez).
 */
class FilesHandler(
    private val fs: FsOps,
    private val store: PairedStore,
    private val index: UploadIndex,
    private val activity: ActivityTracker,
    private val maxPerClient: Int = 4,
    private val staleAfter: Duration = Duration.ofHours(24),
    private val now: () -> Instant = Instant::now,
    /** Aynı kumandanın aynı hedefe yeni HEAD/PUT'unun süren eski yüklemeyi bekleme süresi
     *  (Duraklat → hemen Devam et'te eski PUT henüz kapanmamış olabilir). Başka kumanda beklemez. */
    private val sameClientWait: Duration = Duration.ofSeconds(3),
    private val previews: PreviewMaker? = null,
) : HttpRoutes {
    private class ActiveUpload(val owner: String) {
        val done = CompletableDeferred<Unit>()
    }

    private val active = HashMap<String, Int>()
    private val busy = HashMap<String, ActiveUpload>()
    private val running = HashMap<String, MutableSet<Job>>()
    private val lock = Any()
    private val previewing = Mutex()

    override fun install(route: Route) {
        route.get("/files/download") { authorized(call)?.let { download(call, it) } }
        if (previews != null) route.get("/files/preview") { authorized(call)?.let { preview(call, it, previews) } }
        route.head("/files/upload") { authorized(call)?.let { uploadOffset(call, it) } }
        route.put("/files/upload") { authorized(call)?.let { upload(call, it) } }
        route.route("/files/{...}") {
            handle {
                if (authorized(call) == null) return@handle
                val known = call.request.local.uri.substringBefore('?') in setOf("/files/download", "/files/upload") ||
                    previews != null && call.request.local.uri.substringBefore('?') == "/files/preview"
                if (known) {
                    error(call, 405, ErrorCodes.INVALID_PARAMS, "Desteklenmeyen yöntem")
                } else {
                    error(call, 404, ErrorCodes.NOT_FOUND, "Bilinmeyen uç nokta")
                }
            }
        }
    }

    /** 24 saattir dokunulmayan, dizine kayıtlı `.rcpart` dosyalarını siler (süren yüklemeler hariç). */
    fun cleanup() {
        val limit = now().minus(staleAfter)
        for (part in index.entries()) {
            if (synchronized(lock) { part.key() in busy }) continue
            val p = Path.of(part)
            val mtime = try {
                Files.getLastModifiedTime(p).toInstant()
            } catch (e: NoSuchFileException) {
                index.remove(part)
                continue
            } catch (e: IOException) {
                continue
            }
            if (mtime.isBefore(limit) && runCatching { Files.deleteIfExists(p) }.isSuccess) index.remove(part)
        }
    }

    private suspend fun authorized(call: ApplicationCall): String? {
        val tok = call.request.headers["Authorization"]?.removePrefix("Bearer ")?.takeIf {
            it.isNotEmpty() && call.request.headers["Authorization"]!!.startsWith("Bearer ")
        }
        val client = tok?.let { store.findByToken(it)?.clientId }
        if (client == null) error(call, 401, ErrorCodes.UNAUTHORIZED, "Eşleşme gerekli")
        return client
    }

    private fun acquire(client: String): Boolean = synchronized(lock) {
        val n = active[client] ?: 0
        if (n >= maxPerClient) return false
        active[client] = n + 1
        true
    }

    private fun release(client: String) = synchronized(lock) {
        val n = (active[client] ?: 1) - 1
        if (n <= 0) active.remove(client) else active[client] = n
    }

    /** Kumandanın süren aktarımlarını keser (eşleştirme iptali); yarım yükleme tamamlanmaz. */
    fun cancelClient(client: String) {
        synchronized(lock) { running[client]?.toList() }?.forEach { it.cancel() }
    }

    /** Aktarım [cancelClient]'ın göreceği biçimde kaydedilir; kayıttan önce kalkan eşleşme de reddedilir. */
    private suspend fun cancellable(call: ApplicationCall, client: String, f: suspend () -> Unit) = coroutineScope {
        val job = coroutineContext.job
        synchronized(lock) { running.getOrPut(client) { HashSet() } += job }
        try {
            if (store.list().none { it.clientId == client }) {
                error(call, 401, ErrorCodes.UNAUTHORIZED, "Eşleşme gerekli")
            } else {
                f()
            }
        } finally {
            synchronized(lock) {
                running[client]?.let {
                    it -= job
                    if (it.isEmpty()) running.remove(client)
                }
            }
        }
    }

    /** Eşzamanlılık sınırı ve uyanık tutma ile bir aktarımı çalıştırır. */
    private suspend fun transfer(call: ApplicationCall, client: String, f: suspend () -> Unit) {
        if (!acquire(client)) {
            error(call, 429, ErrorCodes.UNAVAILABLE, "Aynı anda en fazla $maxPerClient aktarım")
            return
        }
        val wake = activity.begin()
        try {
            cancellable(call, client, f)
        } finally {
            wake.close()
            release(client)
        }
    }

    private suspend fun download(call: ApplicationCall, client: String) = transfer(call, client) {
        val p = try {
            fs.resolve(call.request.queryParameters["path"].orEmpty())
        } catch (e: RpcException) {
            return@transfer fsError(call, e)
        }
        val attrs = try {
            Files.readAttributes(p, BasicFileAttributes::class.java)
        } catch (e: IOException) {
            return@transfer error(call, 404, ErrorCodes.NOT_FOUND, "Bulunamadı")
        }
        if (attrs.isDirectory) return@transfer error(call, 400, ErrorCodes.INVALID_PARAMS, "Klasör indirilemez")
        val size = attrs.size()
        val mtime = attrs.lastModifiedTime().toInstant()
        val etag = "\"${size.toString(16)}-${(mtime.epochSecond * 1_000_000_000 + mtime.nano).toString(16)}\""
        val name = p.fileName.toString()

        var range = call.request.headers["Range"]?.let { parseRange(it, size) }
        val ifRange = call.request.headers["If-Range"]
        if (ifRange != null && ifRange != etag) range = null // dosya değişmiş: baştan
        if (range == Unsatisfiable) {
            call.response.header("Content-Range", "bytes */$size")
            return@transfer error(call, 416, ErrorCodes.INVALID_PARAMS, "İstenen aralık dosyada yok")
        }
        val (start, end) = (range as? Partial)?.let { it.start to it.end } ?: (0L to size - 1)
        val headers = Headers.build {
            append("ETag", etag)
            append("Accept-Ranges", "bytes")
            append("Last-Modified", HTTP_DATE.format(mtime.atOffset(ZoneOffset.UTC)))
            append("Content-Disposition", "attachment; filename*=UTF-8''${pathEscape(name)}")
            if (range is Partial) append("Content-Range", "bytes $start-$end/$size")
        }
        call.respond(object : OutgoingContent.WriteChannelContent() {
            override val contentLength = end - start + 1
            override val contentType = ContentType.Application.OctetStream
            override val status = if (range is Partial) HttpStatusCode.PartialContent else HttpStatusCode.OK
            override val headers = headers
            override suspend fun writeTo(channel: ByteWriteChannel) {
                FileChannel.open(p, StandardOpenOption.READ).use { fc ->
                    val buf = ByteArray(CHUNK)
                    var pos = start
                    while (pos <= end) {
                        currentCoroutineContext().ensureActive()
                        val want = minOf(CHUNK.toLong(), end - pos + 1).toInt()
                        val n = fc.read(ByteBuffer.wrap(buf, 0, want), pos)
                        if (n <= 0) break // dosya kısaldı
                        channel.writeFully(buf, 0, n)
                        pos += n
                    }
                    channel.flush()
                }
            }
        })
    }

    private suspend fun preview(call: ApplicationCall, client: String, maker: PreviewMaker) = transfer(call, client) {
        val q = call.request.queryParameters
        val p = try {
            fs.resolve(q["path"].orEmpty())
        } catch (e: RpcException) {
            return@transfer fsError(call, e)
        }
        if (!Files.exists(p)) return@transfer error(call, 404, ErrorCodes.NOT_FOUND, "Bulunamadı")
        if (Files.isDirectory(p)) return@transfer error(call, 400, ErrorCodes.INVALID_PARAMS, "Klasörün küçük hali yok")
        val size = q["size"]?.let { it.toIntOrNull() ?: 0 } ?: PREVIEW_DEFAULT
        if (size !in 64..PREVIEW_MAX) return@transfer error(call, 400, ErrorCodes.INVALID_PARAMS, "Geçersiz boyut")
        // Büyük fotoğraf çok bellek ister: aynı anda bir tane.
        val made = previewing.withLock { withContext(Dispatchers.IO) { maker.make(p, size) } }
            ?: return@transfer error(call, 415, ErrorCodes.UNAVAILABLE, "Küçük hali çıkarılamadı")
        call.response.header("Image-Width", made.width.toString())
        call.response.header("Image-Height", made.height.toString())
        call.respondBytes(made.jpeg, ContentType.Image.JPEG)
    }

    private fun partOf(target: Path): Path = target.resolveSibling(".${target.fileName}$PART_SUFFIX")

    /**
     * Hedefte süren yükleme yoksa ya da aynı kumandanınki [sameClientWait] içinde biterse true;
     * [claim] ise hedefi [client] adına ayırır. Başka kumandanın yüklemesi sürüyorsa hemen false.
     */
    private suspend fun waitFree(key: String, client: String, claim: Boolean): Boolean {
        val deadline = System.nanoTime() + sameClientWait.toNanos()
        while (true) {
            // Ayırma zaman aşımı bloğunun dışında, kilit altında: withTimeoutOrNull bloğun
            // dönüşünden hemen önce de iptal edebilir; içeride ayrılan hedef sahipsiz kalırdı.
            val u = synchronized(lock) {
                busy[key] ?: run {
                    if (claim) busy[key] = ActiveUpload(client)
                    null
                }
            }
            if (u == null) return true
            if (u.owner != client) return false
            val leftMs = (deadline - System.nanoTime()) / 1_000_000
            if (leftMs <= 0) return false
            withTimeoutOrNull(leftMs) { u.done.await() } ?: return false
        }
    }

    private fun free(key: String) {
        synchronized(lock) { busy.remove(key) }?.done?.complete(Unit)
    }

    private suspend fun uploadOffset(call: ApplicationCall, client: String) {
        val q = call.request.queryParameters
        val target = try {
            fs.resolveEntry(q["path"].orEmpty())
        } catch (e: RpcException) {
            return fsError(call, e)
        }
        val part = partOf(target)
        // Aynı kumandanın kesilmiş ama henüz kapanmamış PUT'u bitene kadar beklenir;
        // yoksa ofset eksik okunur ya da çakışma sanılır.
        val free = waitFree(part.toString().key(), client, claim = false)
        q["overwrite"]?.let { ow ->
            if (!free) {
                return error(call, 409, ErrorCodes.CONFLICT, "Bu hedefe başka bir yükleme sürüyor")
            }
            if (Files.exists(target, LinkOption.NOFOLLOW_LINKS) && (Files.isDirectory(target, LinkOption.NOFOLLOW_LINKS) || ow != "1")) {
                return error(call, 409, ErrorCodes.CONFLICT, "Hedef zaten var")
            }
        }
        val off = runCatching { Files.size(part) }.getOrDefault(0L)
        call.response.header("Upload-Offset", off.toString())
        call.respond(HttpStatusCode.OK)
    }

    private suspend fun upload(call: ApplicationCall, client: String) = transfer(call, client) {
        val q = call.request.queryParameters
        val target = try {
            fs.resolveEntry(q["path"].orEmpty())
        } catch (e: RpcException) {
            return@transfer fsError(call, e)
        }
        val size = q["size"]?.toLongOrNull()
        if (size == null || size < 0) return@transfer error(call, 400, ErrorCodes.INVALID_PARAMS, "Geçersiz boyut")
        val overwrite = q["overwrite"] == "1"
        val part = partOf(target)
        val key = part.toString().key()
        if (!waitFree(key, client, claim = true)) {
            return@transfer error(call, 409, ErrorCodes.CONFLICT, "Bu hedefe başka bir yükleme sürüyor")
        }
        try {
            receive(call, target, part, size, overwrite)
        } finally {
            free(key)
        }
    }

    private suspend fun receive(call: ApplicationCall, target: Path, part: Path, size: Long, overwrite: Boolean) {
        if (Files.exists(target, LinkOption.NOFOLLOW_LINKS) && (Files.isDirectory(target, LinkOption.NOFOLLOW_LINKS) || !overwrite)) {
            return error(call, 409, ErrorCodes.CONFLICT, "Hedef zaten var")
        }
        val cur = runCatching { Files.size(part) }.getOrDefault(0L)
        var start = 0L
        call.request.headers["Content-Range"]?.let { cr ->
            val m = CONTENT_RANGE.matchEntire(cr) ?: return error(call, 400, ErrorCodes.INVALID_PARAMS, "Geçersiz Content-Range")
            val (s, e, total) = m.destructured.toList().map { it.toLongOrNull() ?: -1 }
            if (s < 0 || total != size || e < s || e >= size) {
                return error(call, 400, ErrorCodes.INVALID_PARAMS, "Content-Range boyutla uyuşmuyor")
            }
            if (s != cur) {
                call.response.header("Upload-Offset", cur.toString())
                return error(call, 409, ErrorCodes.CONFLICT, "Yükleme ofseti uyuşmuyor")
            }
            start = s
        }
        if (start > 0) {
            index.size(part.toString())?.let { if (it != size) return error(call, 400, ErrorCodes.INVALID_PARAMS, "Yarım yüklemenin boyutu farklı") }
        }

        val fc = try {
            FileChannel.open(part, StandardOpenOption.CREATE, StandardOpenOption.WRITE)
        } catch (e: IOException) {
            return error(call, 500, ErrorCodes.INTERNAL, "Yarım dosya açılamadı")
        }
        index.put(part.toString(), size)
        var n = 0L
        try {
            fc.use {
                if (start == 0L) fc.truncate(0)
                fc.position(start)
                val body = call.receiveChannel()
                val buf = ByteArray(CHUNK)
                val limit = size - start + 1 // bir fazlası: aşımı yakalamak için
                while (n < limit) {
                    currentCoroutineContext().ensureActive()
                    val r = body.readAvailable(buf, 0, minOf(CHUNK.toLong(), limit - n).toInt())
                    if (r == -1) break
                    fc.write(ByteBuffer.wrap(buf, 0, r))
                    n += r
                }
                fc.force(false)
            }
        } catch (e: IOException) {
            return // bağlantı koptu: yarım dosya devam için kalır
        }
        if (start + n > size) {
            Files.deleteIfExists(part)
            index.remove(part.toString())
            return error(call, 400, ErrorCodes.INVALID_PARAMS, "Gövde bildirilen boyutu aşıyor")
        }
        val off = start + n
        call.response.header("Upload-Offset", off.toString())
        if (off < size) return call.respond(HttpStatusCode.NoContent)
        currentCoroutineContext().ensureActive() // iptal edilen kumandanın dosyası yerine konmaz
        try {
            if (overwrite) {
                Files.move(part, target, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
            } else {
                Files.move(part, target) // hedef bu arada oluştuysa FileAlreadyExistsException
            }
        } catch (e: FileAlreadyExistsException) {
            return error(call, 409, ErrorCodes.CONFLICT, "Hedef zaten var")
        } catch (e: IOException) {
            return error(call, 500, ErrorCodes.INTERNAL, "Dosya taşınamadı")
        }
        index.remove(part.toString())
        fs.changed(listOf(target))
        call.respond(HttpStatusCode.Created)
    }

    private suspend fun fsError(call: ApplicationCall, e: RpcException) {
        val status = when (e.code) {
            ErrorCodes.INVALID_PARAMS -> 400
            ErrorCodes.PERMISSION_DENIED -> 403
            ErrorCodes.NOT_FOUND -> 404
            ErrorCodes.CONFLICT -> 409
            ErrorCodes.UNAVAILABLE -> 503
            else -> 500
        }
        error(call, status, e.code, e.message ?: e.code)
    }

    private suspend fun error(call: ApplicationCall, status: Int, code: String, message: String) {
        val body = JsonObject(mapOf("code" to JsonPrimitive(code), "message" to JsonPrimitive(message))).toString()
        call.respondText(body, ContentType.Application.Json, HttpStatusCode.fromValue(status))
    }

    private sealed interface RangeSpec
    private data class Partial(val start: Long, val end: Long) : RangeSpec
    private data object Unsatisfiable : RangeSpec

    /** Tek aralık: `a-b`, `a-`, `-n`. Birden çok aralık → null (tam içerik). */
    private fun parseRange(h: String, size: Long): RangeSpec? {
        if (!h.startsWith("bytes=")) return null
        val spec = h.removePrefix("bytes=").trim()
        if (spec.contains(',')) return null
        val dash = spec.indexOf('-')
        if (dash < 0) return Unsatisfiable
        val a = spec.substring(0, dash).trim()
        val b = spec.substring(dash + 1).trim()
        if (a.isEmpty()) {
            val n = b.toLongOrNull() ?: return Unsatisfiable
            if (n <= 0 || size == 0L) return Unsatisfiable
            return Partial(maxOf(0, size - n), size - 1)
        }
        val start = a.toLongOrNull() ?: return Unsatisfiable
        if (start < 0 || start >= size) return Unsatisfiable
        val end = if (b.isEmpty()) size - 1 else (b.toLongOrNull() ?: return Unsatisfiable)
        if (end < start) return Unsatisfiable
        return Partial(start, minOf(end, size - 1))
    }

    private fun String.key() = if (WINDOWS) lowercase() else this

    private companion object {
        const val PART_SUFFIX = ".rcpart"
        const val CHUNK = 64 * 1024
        const val PREVIEW_DEFAULT = 1280
        const val PREVIEW_MAX = 2048
        val WINDOWS = File.separatorChar == '\\'
        val CONTENT_RANGE = Regex("""^bytes (\d+)-(\d+)/(\d+)$""")
        val HTTP_DATE: DateTimeFormatter = DateTimeFormatter.RFC_1123_DATE_TIME

        /** Go `url.PathEscape` ile aynı kaçış. */
        fun pathEscape(s: String): String = buildString {
            for (b in s.toByteArray(Charsets.UTF_8)) {
                val c = b.toInt() and 0xff
                val ch = c.toChar()
                if (c < 0x80 && (ch.isLetterOrDigit() || ch in "-._~!$&'()*+,;=:@")) append(ch) else append("%%%02X".format(c))
            }
        }
    }
}
