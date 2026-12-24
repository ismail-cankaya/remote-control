package io.rcontrol.agent.netguard

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Duration
import java.time.Instant
import java.util.Base64
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec
import kotlin.math.max

/** Denetim günlüğünün satırı; site adı ve parola yazılmaz. */
@Serializable
data class GuardAuditEntry(
    val at: String, val clientId: String, val name: String, val action: String, val result: String, val detail: String = "",
)

/** Parola sonucu. */
sealed interface PasswordResult {
    data object Ok : PasswordResult
    data class Wrong(val remaining: Int) : PasswordResult
    data class Locked(val retryAfterSeconds: Long) : PasswordResult
}

/**
 * Telefondaki ebeveyn parolası, kumandaların onay anahtarları, yanlış deneme sayacı ve denetim
 * günlüğü (ADR-0087). Parolanın yalnız tuzlu özeti saklanır.
 */
class GuardVault(
    private val dir: File,
    private val now: () -> Instant = Instant::now,
    private val random: SecureRandom = SecureRandom(),
    private val iterations: Int = 210_000,
    /** Dosya adlarının başı; telefonun çocuk modu kendi parolasını ayrı tutar (ADR-0090). */
    name: String = "netguard",
) {
    @Serializable
    private data class Fails(val count: Int = 0, val until: Long = 0)

    @Serializable
    private data class Data(
        val salt: String = "",
        val hash: String = "",
        val iterations: Int = 0,
        /** Kumanda → P-256 açık anahtarı (SPKI, base64). */
        val keys: Map<String, String> = emptyMap(),
        val fails: Map<String, Fails> = emptyMap(),
    )

    private val json = Json { ignoreUnknownKeys = true }
    private val file = File(dir, "$name.json")
    private val log = File(dir, "$name-audit.jsonl")
    private var d: Data = runCatching { json.decodeFromString<Data>(file.readText()) }.getOrDefault(Data())

    val passwordSet: Boolean @Synchronized get() = d.hash.isNotEmpty()

    @Synchronized
    fun setPassword(p: String) {
        val salt = ByteArray(16).also(random::nextBytes)
        // Eski parolayı bilenin parmak izi de geçersiz olsun.
        save(d.copy(salt = b64(salt), hash = b64(derive(p, salt, iterations)), iterations = iterations, keys = emptyMap(), fails = emptyMap()))
    }

    /** [who]'nun denemesi: beş yanlıştan sonra beş dakika beklenir. Deneme doğrulamadan önce sayılır. */
    fun check(who: String, password: String): PasswordResult {
        val (data, left) = synchronized(this) {
            var f = d.fails[who] ?: Fails()
            if (f.until > 0) {
                // Saat geri alınsa da bekleme uzamaz.
                val wait = minOf(f.until - now().toEpochMilli(), LOCKOUT.toMillis())
                if (wait > 0) return PasswordResult.Locked((wait + 999) / 1000)
                f = Fails()
            }
            f = Fails(f.count + 1)
            if (f.count >= ATTEMPTS) f = f.copy(until = now().plus(LOCKOUT).toEpochMilli())
            save(d.copy(fails = d.fails + (who to f)))
            d to max(ATTEMPTS - f.count, 0)
        }
        val dec = Base64.getDecoder()
        val ok = data.hash.isNotEmpty() &&
            MessageDigest.isEqual(derive(password, dec.decode(data.salt), data.iterations), dec.decode(data.hash))
        if (!ok) return PasswordResult.Wrong(left)
        synchronized(this) { save(d.copy(fails = d.fails - who)) }
        return PasswordResult.Ok
    }

    @Synchronized
    fun key(client: String): ByteArray? = d.keys[client]?.let(Base64.getDecoder()::decode)

    /** null: sil. */
    @Synchronized
    fun setKey(client: String, spki: ByteArray?) =
        save(d.copy(keys = if (spki == null) d.keys - client else d.keys + (client to b64(spki))))

    /** Eşleşmesi kalkan kumandadan iz kalmaz (günlük dışında). */
    @Synchronized
    fun forget(client: String) {
        if (client in d.keys || client in d.fails) save(d.copy(keys = d.keys - client, fails = d.fails - client))
    }

    /** Motor kaldırıldı: parola da gider (unutan böyle sıfırlar). */
    @Synchronized
    fun reset() {
        if (d != Data()) save(Data())
    }

    /** Yazılamazsa istisna: günlüksüz işlem yapılmaz. */
    @Synchronized
    fun record(e: GuardAuditEntry) {
        log.appendText(json.encodeToString(GuardAuditEntry.serializer(), e) + "\n")
        if (log.length() > MAX_LOG) {
            val keep = log.readLines().takeLast(KEEP)
            replace(log, keep.joinToString("") { it + "\n" })
        }
    }

    fun entry(client: String, name: String, action: String, result: String, detail: String) =
        GuardAuditEntry(now().toString(), client, name, action, result, detail.take(200))

    /** En yenisi başta. */
    @Synchronized
    fun audit(limit: Int = 200): List<GuardAuditEntry> =
        if (!log.exists()) emptyList()
        else log.readLines().asReversed().asSequence()
            .mapNotNull { runCatching { json.decodeFromString(GuardAuditEntry.serializer(), it) }.getOrNull() }
            .take(limit).toList()

    private fun save(next: Data) {
        replace(file, json.encodeToString(Data.serializer(), next))
        d = next
    }

    private fun replace(f: File, text: String) {
        val tmp = File(f.path + ".tmp")
        tmp.writeText(text)
        Files.move(tmp.toPath(), f.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
    }

    private companion object {
        const val ATTEMPTS = 5
        val LOCKOUT: Duration = Duration.ofMinutes(5)
        const val MAX_LOG = 512 * 1024L
        const val KEEP = 1000

        fun b64(b: ByteArray): String = Base64.getEncoder().encodeToString(b)

        fun derive(p: String, salt: ByteArray, n: Int): ByteArray {
            val spec = PBEKeySpec(p.toCharArray(), salt, n, 256)
            return try {
                SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
            } finally {
                spec.clearPassword()
            }
        }
    }
}
