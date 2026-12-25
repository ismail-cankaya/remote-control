package io.rcontrol.agent.pairing

import io.rcontrol.agent.server.HelloClient
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.time.Instant
import java.util.HexFormat
import java.util.concurrent.CopyOnWriteArrayList

/** Eşleşmiş kumanda. */
data class PairedClient(
    val clientId: String,
    val name: String,
    val platform: String,
    val pairedAt: Instant,
    val lastSeenAt: Instant,
    /** Doluysa misafirdir: o ana dek yalnız ekranı izler (ADR-0097). */
    val guestUntil: Instant? = null,
) {
    val guest: Boolean get() = guestUntil != null
}

/** Eşleşmiş cihaz deposu; token'ın yalnız SHA-256 özeti saklanır. */
interface PairedStore {
    /** Tam eşleşmiş kumanda; misafiri tanımaz. */
    fun findByToken(token: String): PairedClient? = findSession(token)?.takeIf { !it.guest }

    /** Kumanda ya da süresi dolmamış misafir. Yalnız kontrol kanalı içindir: çağıran sınırları uygular. */
    fun findSession(token: String): PairedClient?
    fun add(c: PairedClient, token: String)

    /** Tam eşleşmiş kumandalar; misafirler yalnız [all] ile gelir. */
    fun list(): List<PairedClient> = all().filter { !it.guest }

    /** Süresi dolmamış misafirlerle birlikte hepsi. */
    fun all(): List<PairedClient>

    /** Cihaz hâlâ misafirse siler; arada tam eşleştiyse dokunmaz. */
    fun removeGuest(clientId: String)

    /** Cihazı siler; yoksa false. Dinleyiciler (açık bağlantıları kapatan) çağrılır. */
    fun revoke(clientId: String): Boolean
    fun touch(clientId: String)
    fun addRevokeListener(l: (clientId: String) -> Unit)
}

/** Token'ın tam eşleşmiş kumandası; son görülme zamanı güncellenir. */
fun PairedStore.clientIdForToken(token: String): String? =
    findByToken(token)?.also { touch(it.clientId) }?.clientId

/** `hello` için: kumanda ya da misafir; son görülme zamanı güncellenir. */
fun PairedStore.helloClient(token: String): HelloClient? =
    findSession(token)?.also { touch(it.clientId) }?.let { HelloClient(it.clientId, it.guestUntil) }

/** JSON dosyası deposu (Go `store.PairedStore` ile aynı alanlar); yazma atomiktir. */
class JsonFilePairedStore(
    private val path: Path,
    private val now: () -> Instant = Instant::now,
) : PairedStore {
    @Serializable
    private data class Stored(
        val clientId: String,
        val name: String,
        val platform: String,
        val tokenHash: String,
        val pairedAt: String,
        val lastSeenAt: String,
        val guestUntil: String? = null,
    )

    private val json = Json { prettyPrint = true; ignoreUnknownKeys = true }
    private val listeners = CopyOnWriteArrayList<(String) -> Unit>()
    private var devices: List<Stored> =
        if (Files.exists(path)) {
            try {
                json.decodeFromString(Files.readString(path))
            } catch (e: Exception) {
                throw IllegalStateException("eşleşmiş cihaz listesi bozuk ($path)", e)
            }
        } else {
            emptyList()
        }

    @Synchronized
    override fun findSession(token: String): PairedClient? {
        val want = hash(token).toByteArray()
        var found: Stored? = null
        for (d in devices) if (MessageDigest.isEqual(d.tokenHash.toByteArray(), want)) found = d
        return found?.toClient()?.takeIf { !it.expired() }
    }

    @Synchronized
    override fun add(c: PairedClient, token: String) {
        val d = Stored(c.clientId, c.name, c.platform, hash(token), c.pairedAt.toString(), c.lastSeenAt.toString(), c.guestUntil?.toString())
        commit(devices.filter { it.clientId != c.clientId } + d)
    }

    @Synchronized
    override fun all(): List<PairedClient> = devices.map { it.toClient() }.filter { !it.expired() }

    @Synchronized
    override fun removeGuest(clientId: String) {
        val next = devices.filter { it.clientId != clientId || it.guestUntil == null }
        if (next.size != devices.size) commit(next)
    }

    private fun PairedClient.expired() = guestUntil?.let { !now().isBefore(it) } == true

    override fun revoke(clientId: String): Boolean {
        synchronized(this) {
            val next = devices.filter { it.clientId != clientId }
            if (next.size == devices.size) return false
            commit(next)
        }
        listeners.forEach { runCatching { it(clientId) } }
        return true
    }

    @Synchronized
    override fun touch(clientId: String) {
        if (devices.none { it.clientId == clientId }) return
        val t = now().toString()
        commit(devices.map { if (it.clientId == clientId) it.copy(lastSeenAt = t) else it })
    }

    override fun addRevokeListener(l: (clientId: String) -> Unit) {
        listeners += l
    }

    /** Süresi dolmuş misafirler bu sırada düşer. */
    private fun commit(list: List<Stored>) {
        val next = list.filter { !it.toClient().expired() }
        Files.createDirectories(path.toAbsolutePath().parent)
        val tmp = path.resolveSibling("${path.fileName}.tmp")
        Files.writeString(tmp, json.encodeToString(next))
        Files.move(tmp, path, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        devices = next
    }

    private fun Stored.toClient() =
        PairedClient(clientId, name, platform, Instant.parse(pairedAt), Instant.parse(lastSeenAt), guestUntil?.let(Instant::parse))

    private companion object {
        fun hash(token: String): String =
            HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(token.toByteArray(Charsets.UTF_8)))
    }
}
