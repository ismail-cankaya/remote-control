package io.rcontrol.agent.backup

import io.rcontrol.agent.store.SealedList
import io.rcontrol.agent.store.Sealer
import kotlinx.serialization.Serializable
import java.io.File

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

/** Otomatik yedek ayarları; okunamazsa özellik kapalı sayılır. */
class AutoBackupStore(file: File, sealer: Sealer) :
    SealedList<AutoBackupEntry>(file, sealer, AutoBackupEntry.serializer(), { it.target.deviceId }) {
    /** Eşleşmeleri kumandayla eşitler: listede olmayan cihazın yedeği ve token'ı silinir. */
    fun sync(paired: List<BackupTarget>) {
        val byId = paired.associateBy { it.deviceId }
        rewrite { e -> byId[e.target.deviceId]?.let(e::refreshed) }
    }
}
