package io.rcontrol.agent.device

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

const val CAP_AVAILABLE = "available"
const val CAP_NO_PERMISSION = "no_permission"
const val CAP_UNSUPPORTED = "unsupported"

/** Özellik var ama Bluetooth bağlantısından kullanılamaz (ADR-0042). */
const val CAP_TRANSPORT = "transport_unsupported"

private val CLOSED_ON_BLUETOOTH = setOf("fs.read", "fs.write", "fs.recycle", "screen.view", "screen.control", "screen.record", "clipboard.imageWrite", "camera.stream")

/**
 * Android yetenek tablosu (ADR-0025, ADR-0030, protocol/README.md §5.2). [screen]: ekran yayını
 * kurulu mu (yoksa `screen.*` desteklenmez); dokunma erişilebilirlik ister. [notify]: bildirim
 * yansıtma kurulu mu (ADR-0039). [calls]: gelen arama kurulu mu (ADR-0060). [camera]: `camera.stream`
 * durumu; bağlantıya göre değişir (ADR-0061). [guard]: Güvenlik ağı motoru kurulu mu (ADR-0087). [time]: telefona
 * günlük süre konabiliyor mu (ADR-0111).
 */
fun capabilities(
    p: Permissions, screen: Boolean = false, notify: Boolean = false, calls: Boolean = false,
    camera: String = CAP_UNSUPPORTED, guard: Boolean = false, time: Boolean = false,
): Map<String, String> {
    val acc = if (p.accessibility) CAP_AVAILABLE else CAP_NO_PERMISSION
    val files = if (p.allFiles) CAP_AVAILABLE else CAP_NO_PERMISSION
    return linkedMapOf(
        "power.lock" to acc,
        "android.globalAction" to acc,
        "android.ring" to if (p.find) CAP_AVAILABLE else CAP_NO_PERMISSION,
        "system.info" to CAP_AVAILABLE,
        "audio.volume" to CAP_AVAILABLE,
        "audio.media" to CAP_AVAILABLE,
        "audio.streams" to CAP_AVAILABLE,
        "audio.ringer" to CAP_AVAILABLE, // yalnız "silent" Rahatsız Etmeyin erişimi ister
        "fs.read" to files,
        "fs.write" to files,
        "fs.recycle" to CAP_UNSUPPORTED,
        "power.shutdown" to CAP_UNSUPPORTED,
        "power.restart" to CAP_UNSUPPORTED,
        "power.sleep" to CAP_UNSUPPORTED,
        "power.hibernate" to CAP_UNSUPPORTED,
        "power.logoff" to CAP_UNSUPPORTED,
        "process.list" to CAP_UNSUPPORTED,
        "process.kill" to CAP_UNSUPPORTED,
        "clipboard.read" to CAP_UNSUPPORTED, // Android 10+ arka planda pano okutmaz
        "clipboard.write" to if (p.clipboard) CAP_AVAILABLE else CAP_NO_PERMISSION,
        "clipboard.imageWrite" to if (p.clipboard) CAP_AVAILABLE else CAP_NO_PERMISSION,
        "notification.read" to when {
            !notify -> CAP_UNSUPPORTED
            p.notificationSharing && p.notificationAccess -> CAP_AVAILABLE
            else -> CAP_NO_PERMISSION
        },
        "call.incoming" to when {
            !calls -> CAP_UNSUPPORTED
            p.callSharing && p.notificationAccess -> CAP_AVAILABLE
            else -> CAP_NO_PERMISSION
        },
        "screen.view" to if (screen) CAP_AVAILABLE else CAP_UNSUPPORTED,
        "screen.control" to if (screen) acc else CAP_UNSUPPORTED,
        "screen.record" to if (screen) CAP_AVAILABLE else CAP_UNSUPPORTED, // ADR-0096
        "camera.stream" to camera,
        "netguard" to if (guard) CAP_AVAILABLE else CAP_UNSUPPORTED,
        "alerts.watch" to CAP_AVAILABLE, // yalnız "guard" ve "lock" türleri
        "lock.settings" to CAP_AVAILABLE, // ADR-0108
        "balance.phone" to if (time) CAP_AVAILABLE else CAP_UNSUPPORTED,
    )
}

/** `device.capabilities` sonucu (ve `device.capabilitiesChanged` verisi). */
fun capabilitiesResult(
    p: Permissions, screen: Boolean = false, notify: Boolean = false, bluetooth: Boolean = false, calls: Boolean = false,
    camera: String = CAP_UNSUPPORTED, guard: Boolean = false, guest: Boolean = false, time: Boolean = false,
): JsonObject = buildJsonObject {
    val caps = capabilities(p, screen, notify, calls, camera, guard, time).mapValues { (k, v) ->
        JsonPrimitive(if (guest && k != "screen.view") CAP_UNSUPPORTED else if (bluetooth && k in CLOSED_ON_BLUETOOTH && v != CAP_UNSUPPORTED) CAP_TRANSPORT else v)
    }
    put("capabilities", JsonObject(caps))
    if (guest) put("guest", JsonPrimitive(true))
    put("transport", JsonPrimitive(if (bluetooth) "bluetooth" else "lan"))
    put("session", buildJsonObject {
        put("active", JsonPrimitive(true))
        put("user", JsonNull)
    })
    if (guest) return@buildJsonObject // telefonun izinleri misafiri ilgilendirmez
    fun g(b: Boolean) = JsonPrimitive(if (b) "granted" else "denied")
    put("permissions", buildJsonObject {
        put("accessibility", g(p.accessibility))
        put("allFiles", g(p.allFiles))
        put("notificationPolicy", g(p.notificationPolicy))
        put("batteryOptimization", g(p.batteryOptimization))
        put("notifications", g(p.notifications))
    })
}
