package io.rcontrol.agent.device

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

const val CAP_AVAILABLE = "available"
const val CAP_NO_PERMISSION = "no_permission"
const val CAP_UNSUPPORTED = "unsupported"

/**
 * Android yetenek tablosu (ADR-0025, ADR-0030, protocol/README.md §5.2). [screen]: ekran yayını
 * kurulu mu (yoksa `screen.*` desteklenmez); dokunma erişilebilirlik ister. [notify]: bildirim
 * yansıtma kurulu mu (ADR-0039).
 */
fun capabilities(p: Permissions, screen: Boolean = false, notify: Boolean = false): Map<String, String> {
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
        "screen.view" to if (screen) CAP_AVAILABLE else CAP_UNSUPPORTED,
        "screen.control" to if (screen) acc else CAP_UNSUPPORTED,
    )
}

/** `device.capabilities` sonucu (ve `device.capabilitiesChanged` verisi). */
fun capabilitiesResult(p: Permissions, screen: Boolean = false, notify: Boolean = false): JsonObject = buildJsonObject {
    put("capabilities", JsonObject(capabilities(p, screen, notify).mapValues { JsonPrimitive(it.value) }))
    put("session", buildJsonObject {
        put("active", JsonPrimitive(true))
        put("user", JsonNull)
    })
    fun g(b: Boolean) = JsonPrimitive(if (b) "granted" else "denied")
    put("permissions", buildJsonObject {
        put("accessibility", g(p.accessibility))
        put("allFiles", g(p.allFiles))
        put("notificationPolicy", g(p.notificationPolicy))
        put("batteryOptimization", g(p.batteryOptimization))
        put("notifications", g(p.notifications))
    })
}
