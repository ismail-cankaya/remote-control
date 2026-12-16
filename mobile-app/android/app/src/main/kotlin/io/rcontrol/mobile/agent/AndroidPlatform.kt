package io.rcontrol.mobile.agent

import android.content.Context
import android.os.Build
import android.provider.Settings
import io.rcontrol.agent.device.GlobalAction
import io.rcontrol.agent.device.MediaKey
import io.rcontrol.agent.device.Permissions
import io.rcontrol.agent.device.Platform
import io.rcontrol.agent.device.RingerMode
import io.rcontrol.agent.device.Stream
import io.rcontrol.agent.device.StreamVolume
import io.rcontrol.agent.identity.Identity
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject

/**
 * Android [Platform]'u. Task 9 iskeleti: kimlik ve sürüm gerçek; izinler henüz verilmemiş
 * sayılır, cihaz işlemleri Task 10'da (SystemProbe, AudioControl, erişilebilirlik) doldurulur.
 */
class AndroidPlatform(private val ctx: Context, prefs: AgentPrefs) : Platform {
    override val identity = Identity(
        deviceId = prefs.deviceId,
        deviceName = deviceName(ctx),
        appVersion = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "0",
    )
    override val osVersion = "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})"

    override val permissionChanges: Flow<Unit> = MutableSharedFlow(extraBufferCapacity = 8)

    override fun permissions() = Permissions(
        accessibility = false, allFiles = false, notificationPolicy = false,
        batteryOptimization = false, notifications = false,
    )

    override fun systemInfo(): JsonObject = buildJsonObject {
        put("hostname", JsonPrimitive(identity.deviceName))
        put("osVersion", JsonPrimitive(osVersion))
        put("uptimeSeconds", JsonPrimitive(android.os.SystemClock.elapsedRealtime() / 1000))
        put("cpu", buildJsonObject {
            put("model", JsonPrimitive(Build.HARDWARE))
            put("cores", JsonPrimitive(Runtime.getRuntime().availableProcessors()))
            put("percent", JsonNull)
        })
        put("memory", buildJsonObject {
            put("totalBytes", JsonPrimitive(0))
            put("usedBytes", JsonPrimitive(0))
        })
        put("disks", JsonArray(emptyList()))
        put("network", JsonArray(emptyList()))
        put("battery", JsonNull)
        put("activeWindow", JsonNull)
        put("model", JsonPrimitive("${Build.MANUFACTURER} ${Build.MODEL}"))
    }

    override fun globalAction(a: GlobalAction) = notYet()
    override fun audioStreams(): List<StreamVolume> = notYet()
    override fun setStream(s: Stream, v: Int) = notYet()
    override fun ringerMode(): RingerMode = notYet()
    override fun setRingerMode(m: RingerMode) = notYet()
    override fun mediaKey(k: MediaKey) = notYet()

    private fun notYet(): Nothing = throw UnsupportedOperationException("Task 10")

    companion object {
        fun deviceName(ctx: Context): String =
            Settings.Global.getString(ctx.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() }
                ?: "${Build.MANUFACTURER} ${Build.MODEL}"
    }
}
