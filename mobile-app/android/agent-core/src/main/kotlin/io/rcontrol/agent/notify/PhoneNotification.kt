package io.rcontrol.agent.notify

import io.rcontrol.agent.protocol.Event
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.time.Instant

/**
 * Android'den okunan ham bildirim. Süzme kuralları ([shareable]) burada, okuma `app`
 * modülündedir. `toString` içerik yazmaz: içerik günlüğe düşmemelidir (ADR-0039 §8).
 */
class PhoneNotification(
    val key: String,
    val packageName: String,
    val app: String,
    val title: String,
    val text: String,
    val timeMs: Long,
    val silent: Boolean = false,
    val clearable: Boolean = true,
    /** Uygulama kilit ekranında hiç göstermiyor (`VISIBILITY_SECRET`). */
    val secret: Boolean = false,
    /** Süren iş: `FLAG_ONGOING_EVENT` ya da ön plan servisi. */
    val ongoing: Boolean = false,
    val groupSummary: Boolean = false,
    /** Medya oturumu bildirimi (duraklatılmış müzik süren sayılmaz). */
    val media: Boolean = false,
    /** `Notification.category`. */
    val category: String? = null,
    /** Güncellemede yeniden uyarma (`FLAG_ONLY_ALERT_ONCE`). */
    val alertOnce: Boolean = false,
    val actions: List<PhoneAction> = emptyList(),
) {
    override fun toString() = "PhoneNotification($packageName)"
}

/** Bildirimin düğmesi. [index] uygulamanın düğme sırası, [reply]: metin ister. */
data class PhoneAction(val index: Int, val label: String, val reply: Boolean)

/** Düğmeye neden basılamadı. */
enum class ActionFailure { GONE, LOCKED }

/** Paylaşım ayarları: [enabled] "Bildirim paylaşımı" anahtarı, [muted] kapatılmış paketler,
 * [actions] kumanda yanıt verip düğmelere basabilir (ADR-0051). */
data class NotificationSettings(val enabled: Boolean, val muted: Set<String> = emptySet(), val actions: Boolean = false)

/** Android tarafı; `app` modülünde bildirim dinleyicisi, testlerde sahte. */
interface NotificationPort {
    fun settings(): NotificationSettings

    /** Telefonda açık bildirimler; dinleyici bağlı değilse boş. */
    fun active(): List<PhoneNotification>
    fun cancel(key: String)

    /** Düğmeye basar; [text] yanıt düğmesinin metnidir. Olmazsa nedeni döner. */
    fun act(key: String, action: PhoneAction, text: String?): ActionFailure? = ActionFailure.GONE

    /** Uygulama simgesi (PNG); yoksa null. */
    fun icon(packageName: String): ByteArray?
}

/** Kumandaya giden biçim (protocol/README.md §5.14): metinler sınıra kesilmiş. */
internal data class Item(
    val key: String,
    val packageName: String,
    val app: String,
    val title: String,
    val text: String,
    val timeMs: Long,
    val silent: Boolean,
    val clearable: Boolean,
    val actions: List<PhoneAction> = emptyList(),
) {
    fun json(): JsonObject = buildJsonObject {
        put("key", JsonPrimitive(key))
        put("package", JsonPrimitive(packageName))
        put("app", JsonPrimitive(app))
        put("title", JsonPrimitive(title))
        put("text", JsonPrimitive(text))
        put("time", JsonPrimitive(Instant.ofEpochMilli(timeMs).toString()))
        put("silent", JsonPrimitive(silent))
        put("clearable", JsonPrimitive(clearable))
        if (actions.isNotEmpty()) {
            put("actions", JsonArray(actions.map {
                buildJsonObject {
                    put("index", JsonPrimitive(it.index))
                    put("label", JsonPrimitive(it.label))
                    put("reply", JsonPrimitive(it.reply))
                }
            }))
        }
    }

    fun event() = Event("notification.posted", json())

    override fun toString() = "Item($packageName)"
}

/** Uzun anahtar (uygulamanın verdiği etiket sınırsızdır) taşınmaz. */
private const val MAX_KEY_BYTES = 2048

/** Süren iş sayılan türler: müzik, ilerleme, servis, süren arama. */
private val busyCategories = setOf("transport", "progress", "service", "call")

/** ADR-0039 §5: bu bildirim kumandaya gidebilir mi. [own]: ajanın kendi paketi. */
internal fun PhoneNotification.shareable(s: NotificationSettings, own: String): Boolean =
    s.enabled && packageName != own && packageName !in s.muted &&
        !secret && !ongoing && !groupSummary && !media && category !in busyCategories &&
        key.isNotEmpty() && key.toByteArray().size <= MAX_KEY_BYTES

private const val MAX_ACTIONS = 5

internal fun PhoneNotification.toItem(silent: Boolean = this.silent, withActions: Boolean = false) = Item(
    key, packageName, clip(app.ifBlank { packageName }, 256), clip(title, 1024), clip(text, 4096), timeMs, silent, clearable,
    if (withActions) {
        actions.filter { it.label.isNotBlank() }.take(MAX_ACTIONS).map { it.copy(label = clip(it.label, 128)) }
    } else {
        emptyList()
    },
)

/** [s]'yi en çok [max] UTF-8 bayta indirir; karakteri bölmez, kesilirse "…" ekler. */
fun clip(s: String, max: Int): String {
    if (s.length <= max / 3) return s
    var bytes = 0
    var fit = 0 // "…" (3 bayt) için yer kalan son sınır
    var i = 0
    while (i < s.length) {
        val cp = s.codePointAt(i)
        bytes += when {
            cp < 0x80 -> 1
            cp < 0x800 -> 2
            cp < 0x10000 -> 3
            else -> 4
        }
        if (bytes > max) return s.substring(0, fit) + "…"
        i += Character.charCount(cp)
        if (bytes <= max - 3) fit = i
    }
    return s
}
