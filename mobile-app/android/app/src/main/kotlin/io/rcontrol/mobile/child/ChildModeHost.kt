package io.rcontrol.mobile.child

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.telecom.TelecomManager
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityWindowInfo
import android.accessibilityservice.AccessibilityServiceInfo
import io.rcontrol.agent.child.ChildMode
import io.rcontrol.agent.child.SystemPackages
import io.rcontrol.agent.netguard.GuardVault
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.agent.RcAccessibilityService
import java.io.File

/** Çocuk modunun süreçteki tek durumu ve parolası (ADR-0090). */
object PhoneChildMode {
    /** Parola denemelerinin adı: denemeler hep telefonun başındadır. */
    const val WHO = "phone"

    @Volatile private var mode: ChildMode? = null
    @Volatile private var vault: GuardVault? = null

    /** Çıkış onayı penceresi önde. */
    @Volatile var exitShown = false

    /** Pencere istendi; açılmazsa ekran kısa sürede yeniden kapanır. */
    @Volatile var exitAsked = 0L

    val leaving: Boolean get() = exitShown || exitAsked > 0 && SystemClock.elapsedRealtime() - exitAsked < 3_000

    private fun dir(ctx: Context): File = AgentService.dataDir(ctx).toFile().also { it.mkdirs() }

    fun mode(ctx: Context): ChildMode =
        mode ?: synchronized(this) { mode ?: ChildMode(File(dir(ctx), "child-mode.json")).also { mode = it } }

    fun vault(ctx: Context): GuardVault =
        vault ?: synchronized(this) { vault ?: GuardVault(dir(ctx), name = "child-password").also { vault = it } }

    /** Telefonun kendi paketleri; üreticiye göre değişir. */
    fun system(ctx: Context): SystemPackages {
        val pm = ctx.packageManager
        fun of(action: String) = pm.queryIntentActivities(Intent(action), PackageManager.MATCH_SYSTEM_ONLY)
            .map { it.activityInfo.packageName }
        val calls = buildSet {
            ctx.getSystemService(TelecomManager::class.java)?.defaultDialerPackage?.let(::add)
            ctx.getSystemService(TelecomManager::class.java)?.systemDialerPackage()?.let(::add)
            addAll(of("com.android.phone.EmergencyDialer.DIAL"))
            addAll(of("android.telephony.action.EMERGENCY_ASSISTANCE"))
            addAll(CALL_SCREENS)
        }
        val keyboard = Settings.Secure.getString(ctx.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)?.substringBefore('/')
        val permissions = Intent("android.content.pm.action.REQUEST_PERMISSIONS").resolveActivity(pm)?.packageName
        return SystemPackages(ctx.packageName, setOfNotNull("com.android.systemui", "android", keyboard, permissions), calls - ctx.packageName)
    }

    private fun TelecomManager.systemDialerPackage(): String? =
        if (Build.VERSION.SDK_INT >= 29) runCatching { getSystemDialerPackage() }.getOrNull() else null

    /** Arama ekranı telefon uygulamasından ayrı olan üreticiler. */
    private val CALL_SCREENS = setOf(
        "com.android.phone", "com.android.server.telecom", "com.android.incallui", "com.samsung.android.incallui",
    )
}

/** Erişilebilirlik hizmetine bağlı taraf: pencereleri izler, kapatan ekranı gösterir. Ana iş parçacığında. */
class ChildModeHost(private val service: RcAccessibilityService) {
    private val mode = PhoneChildMode.mode(service)
    private val main = Handler(Looper.getMainLooper())
    private val power = service.getSystemService(PowerManager::class.java)
    private val keyguard = service.getSystemService(KeyguardManager::class.java)
    private val audio = service.getSystemService(AudioManager::class.java)
    private val cover = ChildCover(service, mode, ::exit)
    private var sys = PhoneChildMode.system(service)
    private var watching = false

    private val poll = object : Runnable {
        override fun run() {
            mode.tick(SystemClock.elapsedRealtime(), power.isInteractive)
            look()
            if (watching) main.postDelayed(this, POLL_MS)
        }
    }

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = apply()
    }

    init {
        refresh()
    }

    /** Mod açıldı, kapandı ya da hizmet yeni bağlandı. */
    fun refresh() {
        if (mode.active == watching) return apply()
        watching = mode.active
        // Bölünmüş ekranı görmek için pencere listesi gerekir; mod kapalıyken istenmez.
        service.serviceInfo = service.serviceInfo?.apply {
            flags = if (watching) flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            else flags and AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS.inv()
        }
        if (watching) {
            sys = PhoneChildMode.system(service)
            val f = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
                addAction(Intent.ACTION_USER_PRESENT)
            }
            service.registerReceiver(screen, f)
            main.post(poll)
        } else {
            main.removeCallbacks(poll)
            runCatching { service.unregisterReceiver(screen) }
        }
        apply()
    }

    fun onEvent(e: AccessibilityEvent) {
        if (!watching || e.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = e.packageName?.toString() ?: return
        mode.window(pkg, e.className?.toString().orEmpty(), sys, PhoneChildMode.leaving)
        apply()
    }

    private fun look() {
        if (watching) {
            val seen = runCatching {
                service.windows.filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION }
                    .mapNotNull { it.root?.packageName?.toString() }.toSet()
            }.getOrDefault(emptySet())
            mode.visible(seen, sys, PhoneChildMode.leaving)
        }
        apply()
    }

    private fun apply() {
        // Kilit ekranının ve çalan aramanın önüne geçilmez.
        val show = watching && mode.covered && !PhoneChildMode.leaving && power.isInteractive &&
            !keyguard.isKeyguardLocked && audio.mode != AudioManager.MODE_RINGTONE
        try {
            if (show) cover.show() else cover.hide()
        } catch (ex: RuntimeException) { // hizmet o anda kapanıyor
            Log.w("ChildMode", "ekran kapatılamadı", ex)
        }
    }

    private fun exit() {
        mode.stop()
        refresh()
    }

    fun close() {
        watching = false
        main.removeCallbacks(poll)
        runCatching { service.unregisterReceiver(screen) }
        cover.hide()
    }

    private companion object {
        const val POLL_MS = 1_000L
    }
}
