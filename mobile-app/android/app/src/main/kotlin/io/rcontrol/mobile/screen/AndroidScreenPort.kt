package io.rcontrol.mobile.screen

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Point
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.Display
import android.widget.Toast
import io.rcontrol.agent.screen.Consent
import io.rcontrol.agent.screen.DisplaySize
import io.rcontrol.agent.screen.MediaSession
import io.rcontrol.agent.screen.Quality
import io.rcontrol.agent.screen.ScreenPort
import io.rcontrol.agent.screen.StreamListener
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.agent.RcAccessibilityService
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.distinctUntilChanged

/**
 * Telefonun ekran yayını parçaları (ADR-0030 §5): onay, tek projeksiyon, WebRTC akışı, döndürme,
 * ekranı uyandırma. Yayının durumu ön plan bildirimine yansır ([AgentService.setScreenNote]).
 */
class AndroidScreenPort(private val ctx: Context) : ScreenPort {
    private val main = Handler(Looper.getMainLooper())
    private val displays = ctx.getSystemService(DisplayManager::class.java)
    private val power = ctx.getSystemService(PowerManager::class.java)

    @Suppress("DEPRECATION") // SCREEN_BRIGHT: ekranı açık tutmanın servisten tek yolu
    private val wake = power.newWakeLock(
        PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
        "rcontrol:screen",
    ).apply { setReferenceCounted(false) }

    override fun displaySize(): DisplaySize {
        val p = Point()
        @Suppress("DEPRECATION") // gerçek (döndürülmüş) boyut; API 29'da WindowMetrics yok
        displays.getDisplay(Display.DEFAULT_DISPLAY).getRealSize(p)
        return DisplaySize(p.x, p.y)
    }

    override val displayChanges: Flow<DisplaySize> = callbackFlow {
        val l = object : DisplayManager.DisplayListener {
            override fun onDisplayChanged(id: Int) {
                if (id == Display.DEFAULT_DISPLAY) trySend(displaySize())
            }

            override fun onDisplayAdded(id: Int) = Unit
            override fun onDisplayRemoved(id: Int) = Unit
        }
        displays.registerDisplayListener(l, main)
        awaitClose { displays.unregisterDisplayListener(l) }
    }.distinctUntilChanged()

    override val projectionRevoked: Flow<Unit> get() = ProjectionHolder.revoked

    override fun hasProjection() = ProjectionHolder.hasProjection()

    override suspend fun requestConsent(auto: Boolean, viewer: String): Consent {
        val r = try {
            ProjectionHolder.requestConsent(ctx, auto, viewer) { intent ->
                // Erişilebilirlik bağlıyken arka plandan etkinlik başlatmaya izin var; değilse
                // kullanıcı bildirime dokunarak açar.
                if (RcAccessibilityService.connected) ctx.startActivity(intent) else notifyConsent(intent)
            }
        } finally {
            ctx.getSystemService(NotificationManager::class.java).cancel(CONSENT_NOTIFICATION)
        }
        if (r == true) AgentService.setScreenNote(AgentService.ScreenNote.Standby)
        return when (r) {
            true -> Consent.GRANTED
            false -> Consent.DENIED
            null -> Consent.TIMEOUT
        }
    }

    override suspend fun open(q: Quality, size: DisplaySize, viewer: String, l: StreamListener): MediaSession {
        val s = WebRtcStream.open(ctx, q, size, ctx.resources.displayMetrics.densityDpi, l)
        var recording = false
        streaming = true
        AgentService.setScreenNote(AgentService.ScreenNote.Sharing(viewer))
        return object : MediaSession by s {
            /** Yazı önce gösterilir; bildirimler kapalıysa kayıt açılmaz (ADR-0096). */
            override fun record(on: Boolean): String? {
                if (on == recording) return null
                if (on && !ctx.getSystemService(NotificationManager::class.java).areNotificationsEnabled()) return "no_indicator"
                AgentService.setScreenNote(AgentService.ScreenNote.Sharing(viewer, on))
                val why = s.record(on)
                if (why != null) {
                    AgentService.setScreenNote(AgentService.ScreenNote.Sharing(viewer))
                    return why
                }
                recording = on
                // Bildirim sessizdir; başladığı an ekranda da söylenir.
                if (on) main.post { Toast.makeText(ctx, ctx.localized(R.string.screen_recording_title, viewer), Toast.LENGTH_LONG).show() }
                return null
            }

            override fun close() {
                s.close()
                streaming = false
                AgentService.setScreenNote(if (ProjectionHolder.hasProjection()) AgentService.ScreenNote.Standby else null)
            }
        }
    }

    override fun stopProjection() {
        ProjectionHolder.stop()
        AgentService.setScreenNote(null)
    }

    /** Kilit süreli alınır (sızıntıya karşı) ve yayın sürdükçe yenilenir (ADR-0030 §2). */
    private val renew = object : Runnable {
        override fun run() {
            wake.acquire(MAX_AWAKE_MS)
            main.postDelayed(this, RENEW_MS)
        }
    }

    override fun setAwake(on: Boolean) {
        main.removeCallbacks(renew)
        if (on) {
            wake.acquire(MAX_AWAKE_MS)
            main.postDelayed(renew, RENEW_MS)
        } else if (wake.isHeld) {
            wake.release()
        }
    }

    private fun notifyConsent(intent: Intent) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CONSENT_CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CONSENT_CHANNEL, ctx.localized(R.string.screen_consent_channel), NotificationManager.IMPORTANCE_HIGH),
            )
        }
        val pi = PendingIntent.getActivity(ctx, 3, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        nm.notify(
            CONSENT_NOTIFICATION,
            Notification.Builder(ctx, CONSENT_CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_agent)
                .setContentTitle(ctx.localized(R.string.screen_consent_title))
                .setContentText(ctx.localized(R.string.screen_consent_text))
                .setContentIntent(pi)
                .setAutoCancel(true)
                .setCategory(Notification.CATEGORY_CALL)
                .build(),
        )
    }

    companion object {
        private const val CONSENT_CHANNEL = "screen_consent"
        private const val CONSENT_NOTIFICATION = 47801
        private const val MAX_AWAKE_MS = 30 * 60_000L
        private const val RENEW_MS = 20 * 60_000L

        /** Süren yayın var mı ("açık tut" kapatılınca projeksiyon hemen durabilir mi). */
        @Volatile
        var streaming = false
            private set
    }
}
