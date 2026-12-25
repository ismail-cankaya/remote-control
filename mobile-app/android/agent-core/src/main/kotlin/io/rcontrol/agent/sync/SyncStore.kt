package io.rcontrol.agent.sync

import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.agent.backup.HomeNetwork
import io.rcontrol.agent.store.SealedList
import io.rcontrol.agent.store.Sealer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING

/**
 * Son eşitlemede iki yanın hâli. Okunamazsa boş sayılır: o zaman hiçbir şey silinmez, iki yan
 * birleştirilir.
 */
class SyncState(private val file: File) {
    private val format = ListSerializer(Known.serializer())
    private val known: MutableMap<String, Known> = try {
        if (file.exists()) Json.decodeFromString(format, file.readText()).associateByTo(LinkedHashMap()) { syncKey(it.path) } else LinkedHashMap()
    } catch (_: IOException) {
        LinkedHashMap()
    } catch (_: IllegalArgumentException) {
        LinkedHashMap()
    }
    private var dirty = false
    private var savedAt = System.nanoTime()

    val size get() = known.size

    fun all(): List<Known> = known.values.toList()

    fun put(k: Known) {
        known[syncKey(k.path)] = k
        dirty = true
    }

    fun remove(path: String) {
        if (known.remove(syncKey(path)) != null) dirty = true
    }

    fun saveSometimes() {
        if (System.nanoTime() - savedAt > 5_000_000_000) save()
    }

    fun save() {
        savedAt = System.nanoTime()
        if (!dirty) return
        file.parentFile!!.mkdirs()
        val tmp = File(file.path + ".tmp")
        tmp.writeText(Json.encodeToString(format, all()))
        Files.move(tmp.toPath(), file.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
        dirty = false
    }
}

/** Eşitlenen bir klasör çifti. [target].folder bilgisayardaki, [local] telefondaki klasördür. */
@Serializable
data class SyncEntry(
    val id: String,
    val target: BackupTarget,
    val local: String,
    /** Kendiliğinden eşitlenen ev ağı; null: yalnız elle. */
    val home: HomeNetwork? = null,
    val lastAt: Long = 0,
    val sent: Int = 0,
    val received: Int = 0,
    val trashed: Int = 0,
    val conflicts: Int = 0,
    val failed: Int = 0,
    val skipped: Int = 0,
    val lastError: String? = null,
    val ask: Int = 0,
) {
    fun finished(p: SyncProgress, at: Long) = copy(
        lastAt = at, sent = p.sent, received = p.received, trashed = p.trashed, conflicts = p.conflicts,
        failed = p.failed, skipped = p.skipped, lastError = p.error, ask = p.ask,
    )
}

/** Klasör çiftleri; token içerdiğinden şifrelidir. */
class SyncStore(file: File, sealer: Sealer) : SealedList<SyncEntry>(file, sealer, SyncEntry.serializer(), { it.id }) {
    /** Eşleşmeleri eşitler: token ve adres yenilenir, eşleşmesi silinen bilgisayarın çiftleri kalkar. */
    fun sync(paired: List<BackupTarget>) {
        val byId = paired.associateBy { it.deviceId }
        rewrite { e ->
            byId[e.target.deviceId]?.let { t ->
                e.copy(
                    target = e.target.copy(hosts = t.hosts, fingerprint = t.fingerprint, token = t.token),
                    lastError = e.lastError.takeUnless { it == "unpaired" && t.token != e.target.token },
                )
            }
        }
    }

    /** Aynı bilgisayarla iç içe iki klasör eşitlenmez: dosyalar birbirini çoğaltırdı. */
    fun overlaps(deviceId: String, local: String, remote: String): Boolean = list().any {
        it.target.deviceId == deviceId && (nested(it.local, local, '/') || nested(it.target.folder, remote, '\\'))
    }

    private fun nested(a: String, b: String, sep: Char): Boolean {
        val x = syncKey(a).trimEnd(sep) + sep
        val y = syncKey(b).trimEnd(sep) + sep
        return x.startsWith(y) || y.startsWith(x)
    }
}
