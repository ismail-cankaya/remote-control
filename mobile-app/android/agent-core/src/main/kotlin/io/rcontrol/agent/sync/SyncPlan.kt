package io.rcontrol.agent.sync

import kotlinx.serialization.Serializable
import java.util.Locale
import kotlin.math.abs

/** Bir dosyanın boyu ve değişiklik zamanı (epoch ms). */
@Serializable
data class Stamp(val size: Long, val modified: Long)

/** Bir taraftaki dosya; [path] köke göredir ve `/` ile ayrılır. */
@Serializable
data class SyncFile(val path: String, val size: Long, val modified: Long) {
    val stamp get() = Stamp(size, modified)
}

/** Son eşitlemede iki yandaki hâli. Zamanlar ayrı tutulur: dosya sistemleri yuvarlayabilir. */
@Serializable
data class Known(val path: String, val local: Stamp, val remote: Stamp)

/** Yapılacak iş; [local]/[remote] listelendikleri andaki hâlleridir. */
sealed interface SyncOp {
    val path: String

    /** Telefondan bilgisayara; [old]: bilgisayarda yerine geçeceği dosya. */
    data class Upload(override val path: String, val local: SyncFile, val old: SyncFile?) : SyncOp

    /** Bilgisayardan telefona; [old]: telefonda yerine geçeceği dosya. */
    data class Download(override val path: String, val remote: SyncFile, val old: SyncFile?) : SyncOp

    /** Bilgisayarda çöpe. */
    data class TrashRemote(override val path: String, val remote: SyncFile) : SyncOp

    /** Telefonda çöpe. */
    data class TrashLocal(override val path: String, val local: SyncFile) : SyncOp

    /** İki yanda da var ve kayıt tutmuyor: içerik aynıysa benimsenir, değilse ikisi de kalır. */
    data class Compare(override val path: String, val local: SyncFile, val remote: SyncFile) : SyncOp
}

/** [forgotten]: iki yandan da silinmişler. [skipped]: bilgisayarda olamayacak adlar. */
class SyncPlan(val ops: List<SyncOp>, val adopted: List<Known>, val forgotten: List<String>, val skipped: List<String>)

/** Eşitlemenin çöpü; bilgisayar aynı adı kullanır (`fsops.SyncTrash`). */
const val SYNC_TRASH = "Silinenler (Remote Control)"

/** Windows büyük/küçük harf ayırmaz. */
fun syncKey(path: String): String = path.lowercase(Locale.ROOT)

/** Sistemlerin kendiliğinden oluşturduğu dosyalar ve açık belgelerin kilitleri. */
fun syncIgnored(path: String): Boolean {
    val name = path.substringAfterLast('/').lowercase(Locale.ROOT)
    return name in setOf("desktop.ini", "thumbs.db", ".ds_store", ".nomedia") || name.startsWith("~$") || name.endsWith(".rcpart")
}

private val RESERVED = Regex("(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\\..*)?", RegexOption.IGNORE_CASE)

/** Ad Windows'ta olduğu gibi oluşturulabilir mi. */
fun windowsNameOk(name: String): Boolean =
    name.isNotEmpty() && name.none { it < ' ' || it in "\\/:*?\"<>|" } && name.last() != '.' && name.last() != ' ' && !RESERVED.matches(name)

/** Boy ve zaman aynıysa aynı dosyadır; FAT32 zamanı 2 saniye duyarlıdır. */
fun looksSame(a: SyncFile, b: SyncFile) = a.size == b.size && abs(a.modified - b.modified) <= 2_000

/**
 * Üç yönlü karşılaştırma (ADR-0095): silme yalnız dosya son eşitlemede iki yanda da varken bir
 * yandan kaybolduysa ve öteki yanda hiç değişmediyse uygulanır. Değişiklik silmeyi yener.
 */
fun planSync(local: List<SyncFile>, remote: List<SyncFile>, known: List<Known>): SyncPlan {
    val skipped = mutableListOf<String>()
    fun index(files: List<SyncFile>, phone: Boolean): Map<String, SyncFile> {
        val out = HashMap<String, SyncFile>()
        for (f in files.sortedBy { it.path }) {
            if (syncIgnored(f.path)) continue
            val badName = phone && f.path.split('/').any { !windowsNameOk(it) }
            // Telefonda yalnız harf büyüklüğüyle ayrılan ikinci dosya.
            if (badName || syncKey(f.path) in out) skipped += f.path else out[syncKey(f.path)] = f
        }
        return out
    }
    val l = index(local, phone = true)
    val r = index(remote, phone = false)
    val k = known.associateBy { syncKey(it.path) }
    val ops = mutableListOf<SyncOp>()
    val adopted = mutableListOf<Known>()
    val forgotten = mutableListOf<String>()
    for (key in (l.keys + r.keys + k.keys).sorted()) {
        val a = l[key]
        val b = r[key]
        val base = k[key]
        val aSame = a != null && base != null && a.stamp == base.local
        val bSame = b != null && base != null && b.stamp == base.remote
        when {
            a == null && b == null -> forgotten += key
            a != null && b != null -> when {
                aSame && bSame -> Unit
                aSame -> ops += SyncOp.Download(a.path, b, a)
                bSame -> ops += SyncOp.Upload(b.path, a, b)
                looksSame(a, b) -> adopted += Known(b.path, a.stamp, b.stamp)
                else -> ops += SyncOp.Compare(b.path, a, b)
            }
            a != null -> ops += if (aSame) SyncOp.TrashLocal(a.path, a) else SyncOp.Upload(a.path, a, null)
            b != null -> ops += if (bSame) SyncOp.TrashRemote(b.path, b) else SyncOp.Download(b.path, b, null)
        }
    }
    // Silmeler önce: `a` dosyasının yerine `a/` klasörü gelmiş olabilir.
    ops.sortBy { it !is SyncOp.TrashLocal && it !is SyncOp.TrashRemote }
    return SyncPlan(ops, adopted, forgotten, skipped)
}

/** Yanlışlıkla boşalan ya da takılı olmayan bir klasör, ötekini de boşaltmasın: sorulacak silme sayısı, yoksa 0. */
fun massDelete(plan: SyncPlan, local: Int, remote: Int, known: Int): Int {
    val n = plan.ops.count { it is SyncOp.TrashLocal || it is SyncOp.TrashRemote }
    val emptied = n > 1 && (local == 0 || remote == 0)
    return if (emptied || n > 10 && n * 2 > known) n else 0
}

/** Çakışmada telefondaki sürümün yeni adı. */
fun conflictPath(path: String, stamp: String, n: Int): String {
    val dir = path.substringBeforeLast('/', "")
    val name = path.substringAfterLast('/')
    val dot = name.lastIndexOf('.').takeIf { it > 0 } ?: name.length
    val again = if (n == 0) "" else " $n"
    val out = "${name.substring(0, dot)} (telefondaki, $stamp$again)${name.substring(dot)}"
    return if (dir.isEmpty()) out else "$dir/$out"
}
