package io.rcontrol.agent.device

import io.rcontrol.agent.identity.Identity
import kotlinx.coroutines.flow.Flow
import kotlinx.serialization.json.JsonObject

/** Android izinleri (ADR-0025): `true` = verilmiş. */
data class Permissions(
    val accessibility: Boolean,
    val allFiles: Boolean,
    val notificationPolicy: Boolean,
    val batteryOptimization: Boolean,
    val notifications: Boolean,
    /** "Pano paylaşımı" anahtarı (ADR-0038): Android izni değil, bu uygulamanın ayarı. */
    val clipboard: Boolean = true,
    /** "Bildirim paylaşımı" anahtarı (ADR-0039). */
    val notificationSharing: Boolean = false,
    /** Android bildirim erişimi (`NotificationListenerService`). */
    val notificationAccess: Boolean = false,
    /** "Telefonumu bul" anahtarı (ADR-0054). */
    val find: Boolean = false,
    /** "Gelen aramaları paylaş" anahtarı (ADR-0060). */
    val callSharing: Boolean = false,
)

/** `android.globalAction` eylemleri; [wire] protokol dizgisi. */
enum class GlobalAction(val wire: String) {
    BACK("back"), HOME("home"), RECENTS("recents"), NOTIFICATIONS("notifications"),
    QUICK_SETTINGS("quickSettings"), POWER_DIALOG("powerDialog"), LOCK_SCREEN("lockScreen"),
}

enum class Stream(val wire: String) {
    MEDIA("media"), RING("ring"), NOTIFICATION("notification"), ALARM("alarm"), CALL("call"),
}

enum class RingerMode(val wire: String) { NORMAL("normal"), VIBRATE("vibrate"), SILENT("silent") }

enum class MediaKey(val wire: String) { PLAY_PAUSE("playPause"), NEXT("next"), PREVIOUS("previous"), STOP("stop") }

data class StreamVolume(val stream: Stream, val volume: Int)

/** Platform eylemi izin eksikliğiyle reddedildi; [reason] `accessibility`, `notification_policy`, `all_files`. */
class PermissionDeniedException(val reason: String) : Exception("izin yok: $reason")

/**
 * Android'e özgü işler (ADR-0024). `app` modülü gerçek uygulamayı, testler sahtesini verir.
 * Eylemler izin çalışırken geri alındıysa [PermissionDeniedException] fırlatır.
 */
interface Platform {
    val identity: Identity
    val osVersion: String

    /** Misafirin bildirimlerde görünen adı (ADR-0097). */
    fun guestName(name: String): String = "$name (misafir)"
    fun permissions(): Permissions

    /** Bir izin değişince yayar (izin ekranından dönüşte, erişilebilirlik bağlanınca/kopunca). */
    val permissionChanges: Flow<Unit>

    /** protocol/README.md §5.5 nesnesi. */
    fun systemInfo(): JsonObject
    fun globalAction(a: GlobalAction)

    /** Seviyeler 0–100'e ölçeklenmiş. */
    fun audioStreams(): List<StreamVolume>

    /** [v] 0–100; cihaz en yakın adıma yuvarlar. */
    fun setStream(s: Stream, v: Int)
    fun ringerMode(): RingerMode
    fun setRingerMode(m: RingerMode)
    fun mediaKey(k: MediaKey)

    /**
     * Metni telefonun panosuna yazar (ADR-0038); [sensitive] sistem önizlemesinde gizletir.
     * [by] günlük için kumanda adıdır; metin günlüğe yazılmaz. Android arka planda pano okutmadığı için okuma yoktur.
     */
    fun setClipboard(text: String, sensitive: Boolean, by: String)

    /** Telefon çalıyor mu ("Telefonumu bul", ADR-0054). */
    val ringing: Boolean

    /** Sessizde de yüksek sesle çalar; kendiliğinden susar. */
    fun ring(on: Boolean, by: String)

    /** PNG ya da JPEG; açılamıyorsa [IllegalArgumentException]. */
    fun setClipboardImage(image: ByteArray, by: String)
}
