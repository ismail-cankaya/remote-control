package io.rcontrol.agent.testagent

import io.rcontrol.agent.device.GlobalAction
import io.rcontrol.agent.device.MediaKey
import io.rcontrol.agent.device.Permissions
import io.rcontrol.agent.device.Platform
import io.rcontrol.agent.device.RingerMode
import io.rcontrol.agent.device.Stream
import io.rcontrol.agent.device.StreamVolume
import io.rcontrol.agent.identity.Identity
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * JVM test ajanının sahte telefonu: eylemleri yalnız kaydeder, sesi bellekte tutar.
 * Gerçek cihaza dokunmaz; `system.info` Android biçimindedir (`cpu.percent: null`).
 */
class FakePlatform(override val identity: Identity, allFiles: Boolean) : Platform {
    override val osVersion = "Android 15 (API 35, JVM test ajanı)"
    @Volatile
    var perms = Permissions(accessibility = true, allFiles = allFiles, notificationPolicy = true, batteryOptimization = true, notifications = true)
    val actions = mutableListOf<GlobalAction>()
    private val volumes = mutableMapOf(Stream.MEDIA to 50, Stream.RING to 80, Stream.NOTIFICATION to 80, Stream.ALARM to 100, Stream.CALL to 60)
    private var ringer = RingerMode.NORMAL

    override val permissionChanges = MutableSharedFlow<Unit>(extraBufferCapacity = 8)

    override fun permissions() = perms

    override fun systemInfo(): JsonObject = buildJsonObject {
        put("hostname", JsonPrimitive(identity.deviceName))
        put("osVersion", JsonPrimitive(osVersion))
        put("uptimeSeconds", JsonPrimitive(3600))
        put("cpu", buildJsonObject {
            put("model", JsonPrimitive(""))
            put("cores", JsonPrimitive(Runtime.getRuntime().availableProcessors()))
            put("percent", JsonNull)
        })
        put("memory", buildJsonObject {
            put("totalBytes", JsonPrimitive(8_000_000_000))
            put("usedBytes", JsonPrimitive(5_000_000_000))
        })
        put("disks", JsonArray(emptyList()))
        put("network", JsonArray(emptyList()))
        put("battery", buildJsonObject {
            put("percent", JsonPrimitive(76))
            put("charging", JsonPrimitive(false))
            put("temperatureC", JsonPrimitive(31.5))
            put("health", JsonPrimitive("good"))
        })
        put("activeWindow", JsonNull)
        put("model", JsonPrimitive("JVM Test"))
    }

    @Synchronized
    override fun globalAction(a: GlobalAction) {
        actions += a
    }

    @Synchronized
    override fun audioStreams() = Stream.entries.map { StreamVolume(it, volumes.getValue(it)) }

    @Synchronized
    override fun setStream(s: Stream, v: Int) {
        volumes[s] = v
    }

    @Synchronized
    override fun ringerMode() = ringer

    @Synchronized
    override fun setRingerMode(m: RingerMode) {
        ringer = m
    }

    override fun mediaKey(k: MediaKey) = Unit

    override fun setClipboard(text: String, sensitive: Boolean, by: String) = Unit
    override var ringing = false
    override fun ring(on: Boolean, by: String) {
        ringing = on
    }
    override fun setClipboardImage(image: ByteArray, by: String) = Unit
}
