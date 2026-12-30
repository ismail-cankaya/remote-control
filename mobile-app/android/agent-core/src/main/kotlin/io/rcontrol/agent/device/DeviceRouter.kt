package io.rcontrol.agent.device

import io.rcontrol.agent.camera.CameraManager
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.protocol.Request
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.Router
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.optLong
import io.rcontrol.agent.server.optString
import io.rcontrol.agent.server.string
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.longOrNull
import java.util.Base64

/**
 * Android ajanının cihaz metotları (ADR-0025): `device.*`, `system.info`, `power.lock`,
 * `android.globalAction`, `audio.*`, `clipboard.set`. Diğer `power.*` / `process.*` → `unavailable`;
 * tanınmayan metotlar [next]'e (ör. `fs.*`).
 */
class DeviceRouter(
    private val platform: Platform,
    private val next: Router = Router { _, req -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: ${req.method}") },
    /** Ekran yayını kurulu mu (`screen.*` yetenekleri). */
    private val screen: Boolean = false,
    /** Bildirim yansıtma kurulu mu (`notification.read` yeteneği). */
    private val notify: Boolean = false,
    /** Günlükteki kumanda adı. */
    private val clientName: (ConnectionContext) -> String = { it.clientId ?: "?" },
    /** Gelen arama kurulu mu (`call.incoming` yeteneği). */
    private val calls: Boolean = false,
    /** Telefon kamerası (`camera.stream` yeteneği); null: desteklenmez. */
    private val camera: CameraManager? = null,
    /** Güvenlik ağı motoru kurulu mu; null: köprü yok. */
    private val guard: StateFlow<Boolean>? = null,
    /** Telefona günlük süre konabiliyor mu. */
    private val time: Boolean = false,
) : Router {
    /** `audio.mute` öncesi medya seviyesi. */
    @Volatile
    private var beforeMute: Int? = null

    override suspend fun handle(conn: ConnectionContext, req: Request): JsonElement {
        val p = req.params
        return when (req.method) {
            "device.info" -> {
                val id = platform.identity
                buildJsonObject {
                    put("deviceId", JsonPrimitive(id.deviceId))
                    put("deviceName", JsonPrimitive(id.deviceName))
                    put("platform", JsonPrimitive(id.platform))
                    put("osVersion", JsonPrimitive(platform.osVersion))
                    put("appVersion", JsonPrimitive(id.appVersion))
                }
            }
            "device.capabilities" -> capabilitiesFor(conn)
            "system.info" -> platform.systemInfo()
            "power.lock" -> globalAction(GlobalAction.LOCK_SCREEN)
            "android.globalAction" -> globalAction(enumParam(p, "action", GlobalAction.entries) { it.wire })
            "audio.get" -> mediaState()
            "audio.set" -> {
                val v = volume(p)
                beforeMute = null
                permitted { platform.setStream(Stream.MEDIA, v) }
                mediaState()
            }
            "audio.mute" -> {
                val muted = p.optBool("muted") ?: throw invalidParams("muted gerekli")
                val cur = media()
                if (muted) {
                    if (cur > 0) beforeMute = cur
                    permitted { platform.setStream(Stream.MEDIA, 0) }
                } else if (cur == 0) {
                    permitted { platform.setStream(Stream.MEDIA, beforeMute ?: DEFAULT_UNMUTE) }
                    beforeMute = null
                }
                mediaState()
            }
            "audio.mediaKey" -> {
                val k = enumParam(p, "key", MediaKey.entries) { it.wire }
                permitted { platform.mediaKey(k) }
                EMPTY
            }
            "audio.streams" -> buildJsonObject {
                put("streams", JsonArray(platform.audioStreams().map { streamJson(it) }))
            }
            "audio.setStream" -> {
                val s = enumParam(p, "stream", Stream.entries) { it.wire }
                val v = volume(p)
                permitted { platform.setStream(s, v) }
                streamJson(platform.audioStreams().first { it.stream == s })
            }
            "audio.ringerMode" -> ringerJson(platform.ringerMode())
            "audio.setRingerMode" -> {
                val m = enumParam(p, "mode", RingerMode.entries) { it.wire }
                if (m == RingerMode.SILENT && !platform.permissions().notificationPolicy) {
                    throw denied("notification_policy")
                }
                permitted { platform.setRingerMode(m) }
                ringerJson(platform.ringerMode())
            }
            "clipboard.set" -> setClipboard(p, clientName(conn))
            "android.ring" -> {
                if (!platform.permissions().find) throw denied("find_not_allowed")
                p.optBool("on")?.let { on ->
                    try {
                        platform.ring(on, clientName(conn))
                    } catch (e: RuntimeException) {
                        throw RpcException(ErrorCodes.UNAVAILABLE, "Telefon çalınamadı (${e.javaClass.simpleName})")
                    }
                }
                buildJsonObject { put("ringing", JsonPrimitive(platform.ringing)) }
            }
            "clipboard.setImage" -> setClipboardImage(conn, p)
            "clipboard.get" -> throw RpcException(
                ErrorCodes.UNAVAILABLE, "Android, arka plandaki uygulamaya panoyu okutmaz", reason("unsupported"),
            )
            "power.shutdown", "power.restart", "power.cancel", "power.state", "power.sleep",
            "power.hibernate", "power.logoff", "process.list", "process.kill",
            -> throw RpcException(ErrorCodes.UNAVAILABLE, "Bu işlem telefonda desteklenmiyor")
            else -> next.handle(conn, req)
        }
    }

    private fun capabilitiesFor(c: ConnectionContext) = capabilitiesResult(
        platform.permissions(), screen, notify, c.bluetooth, calls, camera?.capability(c) ?: CAP_UNSUPPORTED, guard?.value ?: false, c.guest, time,
    )

    /** İzin ve kamera değişikliklerini eşleşmiş bağlantılara `device.capabilitiesChanged` olarak yayar. */
    suspend fun broadcastCapabilityChanges(connections: () -> Collection<ConnectionContext>) = coroutineScope {
        suspend fun broadcast() = connections().filter { it.paired }.forEach { c ->
            runCatching { c.send(Event("device.capabilitiesChanged", capabilitiesFor(c))) }
        }
        // Yetenek kameranın kime açık olduğuna bağlıdır; ayar değişikliği yayılmaz.
        camera?.let { cam -> launch { cam.status.map { it.clientId }.distinctUntilChanged().drop(1).collect { broadcast() } } }
        guard?.let { g -> launch { g.drop(1).collect { broadcast() } } }
        platform.permissionChanges.collect { broadcast() }
    }

    private fun globalAction(a: GlobalAction): JsonElement {
        if (!platform.permissions().accessibility) throw denied("accessibility")
        permitted { platform.globalAction(a) }
        return EMPTY
    }

    private fun checkClipboard() {
        if (!platform.permissions().clipboard) {
            throw RpcException(ErrorCodes.PERMISSION_DENIED, "Pano paylaşımı bu telefonda kapalı", reason("clipboard_not_allowed"))
        }
    }

    private val inbox = ImageInbox()

    private fun setClipboardImage(conn: ConnectionContext, p: JsonObject?): JsonElement {
        checkClipboard()
        val id = p.string("id")
        val offset = p.optLong("offset")?.takeIf { it in 0..ImageInbox.MAX_BYTES } ?: throw invalidParams("offset gerekli")
        val size = p.optLong("size")?.takeIf { it in 1..ImageInbox.MAX_BYTES } ?: throw invalidParams("size 1 bayt - 16 MiB olmalı")
        try {
            val image = inbox.add(id, offset.toInt(), size.toInt(), Base64.getDecoder().decode(p.string("data")))
            if (image != null) platform.setClipboardImage(image, clientName(conn))
            else if (offset == 0L) conn.invokeOnClose { inbox.drop(id) }
        } catch (e: IllegalArgumentException) {
            throw invalidParams(e.message ?: "görsel açılamadı")
        } catch (e: RuntimeException) {
            throw RpcException(ErrorCodes.UNAVAILABLE, "Panoya yazılamadı (${e.javaClass.simpleName})")
        }
        return EMPTY
    }

    private fun setClipboard(p: JsonObject?, by: String): JsonElement {
        checkClipboard()
        val text = p.optString("text") ?: throw invalidParams("text gerekli")
        if (text.isEmpty() || '\u0000' in text || text.toByteArray().size > MAX_CLIPBOARD_BYTES) {
            throw invalidParams("text 1 bayt - 128 KiB olmalı ve NUL içermemeli")
        }
        val sensitive = p.optBool("sensitive") ?: false
        try {
            platform.setClipboard(text, sensitive, by)
        } catch (e: RuntimeException) {
            throw RpcException(ErrorCodes.UNAVAILABLE, "Panoya yazılamadı (${e.javaClass.simpleName})")
        }
        return EMPTY
    }

    private inline fun permitted(f: () -> Unit) {
        try {
            f()
        } catch (e: PermissionDeniedException) {
            throw denied(e.reason)
        } catch (e: SecurityException) {
            throw RpcException(ErrorCodes.PERMISSION_DENIED, "İşletim sistemi izin vermedi")
        }
    }

    private fun media() = platform.audioStreams().first { it.stream == Stream.MEDIA }.volume

    private fun mediaState(): JsonElement {
        val v = media()
        return buildJsonObject {
            put("volume", JsonPrimitive(v))
            put("muted", JsonPrimitive(v == 0))
        }
    }

    private fun streamJson(s: StreamVolume) = buildJsonObject {
        put("stream", JsonPrimitive(s.stream.wire))
        put("volume", JsonPrimitive(s.volume))
    }

    private fun ringerJson(m: RingerMode) = buildJsonObject { put("mode", JsonPrimitive(m.wire)) }

    private companion object {
        val EMPTY = JsonObject(emptyMap())

        /** Hatırlanan seviye yokken sesi açınca kullanılan medya seviyesi. */
        const val DEFAULT_UNMUTE = 50

        /** protocol/README.md §5.13. */
        const val MAX_CLIPBOARD_BYTES = 128 shl 10

        fun reason(r: String) = JsonObject(mapOf("reason" to JsonPrimitive(r)))

        fun denied(reason: String) = RpcException(
            ErrorCodes.PERMISSION_DENIED, "Telefonda izin verilmedi ($reason)",
            reason(reason),
        )

        fun <T> enumParam(p: JsonObject?, key: String, values: List<T>, wire: (T) -> String): T {
            val s = p.optString(key) ?: throw invalidParams("$key gerekli")
            return values.firstOrNull { wire(it) == s } ?: throw invalidParams("bilinmeyen $key: $s")
        }

        fun volume(p: JsonObject?): Int {
            val v = (p?.get("volume") as? JsonPrimitive)?.takeIf { !it.isString }?.longOrNull
            if (v == null || v !in 0..100) throw invalidParams("volume 0..100 tam sayı olmalı")
            return v.toInt()
        }
    }
}
