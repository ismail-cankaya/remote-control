package io.rcontrol.agent.backup

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING

/** Otomatik yedeğin çalıştığı ağ: açıldığı anda bağlı olunan Wi-Fi'ın ağ geçidi ve öneki. */
@Serializable
data class HomeNetwork(val gateway: String, val prefix: Int) {
    /** Adres bu ağın içinde mi; ad (DNS) ya da IPv6 ise false. */
    fun contains(host: String): Boolean {
        val a = ipv4(host) ?: return false
        val g = ipv4(gateway) ?: return false
        if (prefix !in 8..32) return false
        val mask = -1 shl (32 - prefix)
        return a and mask == g and mask
    }

    private fun ipv4(s: String): Int? {
        val parts = s.split('.')
        if (parts.size != 4) return null
        return parts.fold(0) { acc, p ->
            val n = p.toIntOrNull()?.takeIf { it in 0..255 && p.length <= 3 } ?: return null
            acc shl 8 or n
        }
    }
}

/** Bir bilgisayara otomatik yedek. Yalnız [since] sonrasında eklenen fotoğraflar gönderilir. */
@Serializable
data class AutoBackupEntry(
    val target: BackupTarget,
    val home: HomeNetwork,
    val since: Long,
    /** Kamera dışındaki klasörler de (ekran görüntüsü, indirilen…). */
    val allFolders: Boolean = false,
    val videos: Boolean = false,
    /** Son çalışma; 0: henüz çalışmadı. */
    val lastAt: Long = 0,
    val lastDone: Int = 0,
    val lastError: String? = null,
) {
    /** Kumandanın bildiği güncel adres ve token; hedef klasör korunur. */
    fun refreshed(t: BackupTarget): AutoBackupEntry =
        copy(
            target = target.copy(hosts = t.hosts, fingerprint = t.fingerprint, token = t.token),
            // Yeniden eşleştirildi: yine denenebilir.
            lastError = lastError.takeUnless { t.token != target.token },
        )
}

/** Dosyayı şifreleyip çözer (Android'de Keystore anahtarıyla). */
interface Sealer {
    fun seal(plain: ByteArray): ByteArray

    /** Çözülemezse [java.security.GeneralSecurityException]. */
    fun open(sealed: ByteArray): ByteArray
}

/** Otomatik yedek ayarları. Token içerdiğinden dosya şifrelidir; okunamazsa özellik kapalı sayılır. */
class AutoBackupStore(private val file: File, private val sealer: Sealer) {
    private val json = Json { ignoreUnknownKeys = true }

    @Synchronized
    fun list(): List<AutoBackupEntry> = try {
        if (!file.exists()) emptyList() else json.decodeFromString(sealer.open(file.readBytes()).decodeToString())
    } catch (_: IOException) {
        emptyList()
    } catch (_: java.security.GeneralSecurityException) {
        emptyList()
    } catch (_: IllegalArgumentException) { // bozuk JSON
        emptyList()
    }

    fun get(deviceId: String): AutoBackupEntry? = list().firstOrNull { it.target.deviceId == deviceId }

    @Synchronized
    fun put(entry: AutoBackupEntry) = write(list().filter { it.target.deviceId != entry.target.deviceId } + entry)

    @Synchronized
    fun remove(deviceId: String) = write(list().filter { it.target.deviceId != deviceId })

    /** Kayıt hâlâ varsa değiştirir; arada kapatılmışsa geri getirmez. */
    @Synchronized
    fun update(deviceId: String, change: (AutoBackupEntry) -> AutoBackupEntry) {
        get(deviceId)?.let { put(change(it)) }
    }

    /** Eşleşmeleri kumandayla eşitler: listede olmayan cihazın yedeği ve token'ı silinir. */
    @Synchronized
    fun sync(paired: List<BackupTarget>) {
        val old = list()
        val byId = paired.associateBy { it.deviceId }
        val next = old.mapNotNull { e -> byId[e.target.deviceId]?.let(e::refreshed) }
        if (next != old) write(next)
    }

    private fun write(entries: List<AutoBackupEntry>) {
        if (entries.isEmpty()) {
            file.delete()
            return
        }
        val tmp = File(file.path + ".tmp")
        tmp.writeBytes(sealer.seal(json.encodeToString(entries).encodeToByteArray()))
        Files.move(tmp.toPath(), file.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
    }
}
