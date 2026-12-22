package io.rcontrol.agent.backup

import io.rcontrol.agent.audio.PinnedTrust
import kotlinx.serialization.Serializable
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLConnection
import java.net.URLEncoder
import java.security.SecureRandom
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import kotlin.math.abs

/** Yedeğin gideceği bilgisayar; [hosts] birincil adres önde olmak üzere `adres to port`. */
@Serializable
data class BackupTarget(
    val deviceId: String,
    val hosts: List<Pair<String, Int>>,
    val fingerprint: String,
    val token: String,
    /** Bilgisayardaki klasör. */
    val folder: String,
    /** Klasörün içinde `yıl-ay` klasörleri açılır. */
    val monthly: Boolean = true,
)

/** Yedeklenecek fotoğraf ya da video. [taken] çekim zamanıdır (epoch ms). */
class BackupItem(
    val id: Long,
    val name: String,
    val size: Long,
    val taken: Long,
    val video: Boolean = false,
    val open: () -> InputStream,
) {
    /** Yedeklendi kaydının anahtarı; Android'in kimliği yeniden taramada değişebilir. */
    val key: String get() = "$name|$size|$taken"
}

/** Yükleme olmadı ve aynı istek yinelenirse yine olmaz. [code]: unpaired, forbidden, no_space, refused. */
class BackupRefused(val code: String) : IOException(code)

/** Windows dosya adında geçersiz karakterleri ve ayrılmış adları düzeltir. */
fun windowsFileName(name: String): String {
    var s = name.map { if (it < ' ' || it in "\\/:*?\"<>|") '_' else it }.joinToString("").trimEnd('.', ' ')
    val dot = s.lastIndexOf('.').takeIf { it > 0 } ?: s.length
    if (dot > 150) s = s.take(150) + s.substring(dot).take(20)
    val base = s.substringBefore('.').trim().uppercase()
    val reserved = base in setOf("CON", "PRN", "AUX", "NUL") || Regex("(COM|LPT)[0-9]").matches(base)
    return if (s.isBlank()) "dosya" else if (reserved) "_$s" else s
}

private val MONTH = DateTimeFormatter.ofPattern("yyyy-MM")

/** [n]. ad denemesi: `IMG.jpg`, `IMG (1).jpg`… */
fun backupPath(
    folder: String, item: BackupItem, n: Int, zone: ZoneId = ZoneId.systemDefault(), monthly: Boolean = true,
): String {
    val name = windowsFileName(item.name)
    val dot = name.lastIndexOf('.').takeIf { it > 0 } ?: name.length
    val file = if (n == 0) name else "${name.substring(0, dot)} ($n)${name.substring(dot)}"
    val month = if (monthly) "${MONTH.format(Instant.ofEpochMilli(item.taken).atZone(zone))}\\" else ""
    return "${folder.trimEnd('\\')}\\$month$file"
}

/**
 * Bilgisayara `/files/upload` ile yedekler (protokol §9). Yarım kalan yükleme kaldığı yerden
 * sürer, var olan dosyanın üzerine yazılmaz, hiçbir şey silinmez. Bağlantı parmak izine sabitlidir.
 */
class BackupUploader(
    private val target: BackupTarget,
    private val address: Pair<String, Int>,
    /** Otomatik yedek bağlantıyı Wi-Fi'a sabitler. */
    private val connect: (URL) -> URLConnection = URL::openConnection,
) {
    @Volatile
    private var current: HttpURLConnection? = null

    @Volatile
    private var cancelled = false

    private val sockets = SSLContext.getInstance("TLS")
        .apply { init(null, arrayOf(PinnedTrust(target.fingerprint)), SecureRandom()) }.socketFactory

    /** Süren yüklemeyi keser; alınan kısım bilgisayarda kalır. */
    fun cancel() {
        cancelled = true
        current?.disconnect()
    }

    /**
     * Yükler ve bilgisayardaki yolu döner. Aynı adda, aynı boyutta ve zamanda dosya zaten varsa
     * göndermez. Ağ hatası [IOException], kalıcı ret [BackupRefused].
     */
    fun upload(item: BackupItem, onProgress: (Long) -> Unit): String {
        for (n in 0..99) {
            val path = backupPath(target.folder, item, n, monthly = target.monthly)
            val head = request("HEAD", path, "overwrite" to "0", "parents" to "1", "size" to "${item.size}")
            val status = head.responseCode
            if (status == 409) {
                val size = head.getHeaderField("Existing-Size")?.toLongOrNull()
                // Boyut yoksa hedef klasördür ya da başka yükleme sürüyor.
                    ?: throw IOException("hedef meşgul")
                val modified = head.getHeaderField("Existing-Modified")?.toLongOrNull() ?: 0
                // FAT32 zamanı 2 saniye duyarlıdır.
                if (size == item.size && abs(modified - item.taken) <= 2_000) return path
                continue
            }
            check(status)
            val done = head.getHeaderField("Upload-Offset")?.toLongOrNull() ?: throw IOException("Upload-Offset yok")
            when (put(item, path, if (done < item.size) done else 0, onProgress)) {
                201 -> return path
                409 -> continue // araya başka dosya girdi
                400 -> if (put(item, path, 0, onProgress) == 201) return path else throw IOException("yükleme bitmedi")
                else -> throw IOException("yükleme bitmedi")
            }
        }
        throw BackupRefused("refused")
    }

    private fun put(item: BackupItem, path: String, offset: Long, onProgress: (Long) -> Unit): Int {
        val c = request(
            "PUT", path, "size" to "${item.size}", "overwrite" to "0", "parents" to "1", "modified" to "${item.taken}",
        )
        c.doOutput = true
        c.setFixedLengthStreamingMode(item.size - offset)
        if (offset > 0) c.setRequestProperty("Content-Range", "bytes $offset-${item.size - 1}/${item.size}")
        item.open().use { input ->
            var skip = offset
            while (skip > 0) {
                val n = input.skip(skip)
                if (n <= 0) throw BackupRefused("changed")
                skip -= n
            }
            c.outputStream.use { out ->
                val buf = ByteArray(64 * 1024)
                var sent = offset
                onProgress(sent)
                while (sent < item.size) {
                    if (cancelled) throw IOException("durduruldu")
                    val n = input.read(buf, 0, minOf(buf.size.toLong(), item.size - sent).toInt())
                    if (n < 0) throw BackupRefused("changed") // dosya listelendikten sonra kısaldı
                    out.write(buf, 0, n)
                    sent += n
                    onProgress(sent)
                }
            }
        }
        val status = c.responseCode
        if (status != 409 && status != 400) check(status)
        return status
    }

    private fun check(status: Int) = when (status) {
        in 200..299 -> Unit
        401 -> throw BackupRefused("unpaired")
        403 -> throw BackupRefused("forbidden")
        404 -> throw BackupRefused("folder")
        507 -> throw BackupRefused("no_space")
        429, 503 -> throw IOException("HTTP $status")
        else -> throw BackupRefused("refused")
    }

    private fun request(method: String, path: String, vararg query: Pair<String, String>): HttpURLConnection {
        if (cancelled) throw IOException("durduruldu")
        val q = (listOf("path" to path) + query).joinToString("&") { (k, v) -> "$k=${URLEncoder.encode(v, "UTF-8")}" }
        val c = connect(URL("https", address.first, address.second, "/files/upload?$q")) as HttpsURLConnection
        c.sslSocketFactory = sockets
        c.setHostnameVerifier { _, _ -> true } // kimlik parmak iziyle doğrulanır
        c.requestMethod = method
        c.connectTimeout = 5_000
        c.readTimeout = 30_000
        c.instanceFollowRedirects = false
        c.useCaches = false
        c.setRequestProperty("Authorization", "Bearer ${target.token}")
        current = c
        return c
    }
}
