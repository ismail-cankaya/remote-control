package io.rcontrol.mobile.agent

import android.content.Context
import android.os.Build
import android.provider.Settings
import android.util.Log
import io.rcontrol.agent.device.GlobalAction
import io.rcontrol.agent.device.MediaKey
import io.rcontrol.agent.device.PermissionDeniedException
import io.rcontrol.agent.device.Platform
import io.rcontrol.agent.device.RingerMode
import io.rcontrol.agent.device.Stream
import io.rcontrol.agent.identity.Identity
import io.rcontrol.mobile.R
import kotlinx.coroutines.flow.Flow

/** Android [Platform]'u: kimlik, izinler, sistem bilgisi, ses, erişilebilirlik eylemleri. */
class AndroidPlatform(
    ctx: Context,
    prefs: AgentPrefs,
    private val permissions: PermissionWatcher,
    storage: StorageRoots,
) : Platform {
    override val identity = Identity(
        deviceId = prefs.deviceId,
        deviceName = deviceName(ctx),
        appVersion = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "0",
    )
    override val osVersion = "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})"
    private val model = "${Build.MANUFACTURER.replaceFirstChar { it.uppercase() }} ${Build.MODEL}"
    private val app = ctx.applicationContext
    override fun guestName(name: String): String = app.getString(R.string.guest_name, name)
    private val probe = SystemProbe(ctx, storage)
    private val audio = AudioControl(ctx)
    private val clipboard = TextClipboard(ctx)
    private val imageClipboard = ImageClipboard(ctx)

    override val permissionChanges: Flow<Unit> = permissions.changes
    override fun permissions() = permissions.current

    override fun systemInfo() = probe.info(identity.deviceName, osVersion, model)

    override fun globalAction(a: GlobalAction) {
        if (!RcAccessibilityService.perform(a)) throw PermissionDeniedException("accessibility")
    }

    override fun audioStreams() = audio.streams()
    override fun setStream(s: Stream, v: Int) = audio.setStream(s, v)
    override fun ringerMode() = audio.ringerMode()
    override fun setRingerMode(m: RingerMode) = audio.setRingerMode(m)
    override fun mediaKey(k: MediaKey) = audio.mediaKey(k)
    override fun setClipboard(text: String, sensitive: Boolean, by: String) {
        clipboard.write(text, sensitive)
        Log.i("AndroidPlatform", "pano aktarımı: gelen, karakter=${text.codePointCount(0, text.length)} kumanda=$by")
    }

    override val ringing get() = PhoneRinger.ringing
    override fun ring(on: Boolean, by: String) {
        if (on) PhoneRinger.start(app, by) else PhoneRinger.stop()
        Log.i("AndroidPlatform", "telefonumu bul: açık=$on kumanda=$by")
    }

    override fun setClipboardImage(image: ByteArray, by: String) {
        imageClipboard.write(image)
        Log.i("AndroidPlatform", "pano görseli: gelen, bayt=${image.size} kumanda=$by")
    }

    companion object {
        fun deviceName(ctx: Context): String =
            Settings.Global.getString(ctx.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() }
                ?: "${Build.MANUFACTURER} ${Build.MODEL}"
    }
}
