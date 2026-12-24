package io.rcontrol.agent.calls

/**
 * Arama bildirimi olabilecek ham bildirim (ADR-0060). Ayırma kuralı ([ringing]) burada, okuma
 * `app` modülündedir. `toString` arayanı yazmaz: günlüğe düşmemelidir.
 */
class CallNotice(
    val key: String,
    val packageName: String,
    val app: String,
    val caller: String,
    val timeMs: Long,
    /** `Notification.category`. */
    val category: String? = null,
    /** `Notification.EXTRA_CALL_TYPE` (Android 12+ arama biçimi); yoksa null. */
    val callType: Int? = null,
    /** Tam ekran isteği var: telefon çalarken ekranı kaplar, süren görüşmede olmaz. */
    val fullScreen: Boolean = false,
    /** Süre sayacı görünüyor: görüşme başlamış. */
    val chronometer: Boolean = false,
    /** Telefonun ses kipi görüşmede: arama yanıtlanmış. */
    val inCall: Boolean = false,
    /** Uygulama kilit ekranında hiç göstermiyor (`VISIBILITY_SECRET`). */
    val secret: Boolean = false,
    val groupSummary: Boolean = false,
    /** Telefonun bu arama için yapabildikleri (ADR-0091). */
    val actions: Set<CallAction> = emptySet(),
) {
    override fun toString() = "CallNotice($packageName)"
}

/** `Notification.CallStyle.CALL_TYPE_INCOMING`. */
private const val TYPE_INCOMING = 1

/**
 * Bu bildirim şu an çalan bir arama mı. Arama biçimi varsa türü kesindir (süren ve elenen
 * aramalar çalmaz); yoksa arama kategorisinde tam ekran isteyen ve süre saymayan bildirim.
 */
internal fun CallNotice.ringing(): Boolean = when {
    groupSummary -> false
    callType != null -> callType == TYPE_INCOMING
    else -> category == "call" && fullScreen && !chronometer
}

/**
 * Çaldığı bilinen aramanın güncellemesi hâlâ çalan arama mı. Bazı telefon uygulamaları arama
 * ekranı açılınca bildirimi sadeleştirir: tam ekran isteği ve kategori kalkar, telefon çalmayı
 * sürdürür. Yalnız görüşmenin başladığını gösteren bir işaret bitirir. [duringCall]: çalmaya
 * başladığında telefon zaten görüşmedeydi (bekleyen arama), ses kipi bir şey anlatmaz.
 */
internal fun CallNotice.stillRinging(duringCall: Boolean = false): Boolean = when {
    groupSummary -> false
    callType != null -> callType == TYPE_INCOMING
    else -> (category == null || category == "call") && !chronometer && (!inCall || duringCall)
}

/** Aramayı yanıtlama ve reddetme; [wire] protokoldeki adı. */
enum class CallAction(val wire: String) { ANSWER("answer"), DECLINE("decline") }

/**
 * [enabled]: "Gelen aramaları paylaş" anahtarı; [muted]: bildirimi hiç gönderilmeyen paketler;
 * [actions]: "Bilgisayardan yanıtlama" anahtarı.
 */
data class CallSettings(val enabled: Boolean, val muted: Set<String> = emptySet(), val actions: Boolean = false)

/** Android tarafı; testlerde sahte. */
interface CallPort {
    fun settings(): CallSettings

    /** Telefonda açık bildirimler; dinleyici bağlı değilse boş. */
    fun active(): List<CallNotice>

    /** Çalan zili susturur; hiçbir yol işe yaramadıysa false. */
    fun silence(): Boolean

    /** [key] bildirimindeki aramaya [action]'ı uygular; istek iletilemediyse false. */
    fun act(key: String, action: CallAction): Boolean

    /** [silence]'ın değiştirdiğini geri alır; değişen bir şey yoksa etkisizdir. */
    fun restore()
}
