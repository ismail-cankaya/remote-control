package io.rcontrol.mobile.agent

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import android.service.notification.NotificationListenerService.HINT_HOST_DISABLE_CALL_EFFECTS
import io.rcontrol.agent.calls.Ringer
import io.rcontrol.agent.calls.RingerHold

/**
 * Çalan zili susturur ve eski durumu geri koyar (ADR-0060 §4). Sisteme "arama sesini kapat" isteği
 * verilir; uyup uymadığı anlaşılamadığı için zil kipi de geçici olarak titreşime alınır.
 */
object CallSilencer {
    private const val HELD = "callRingerHeld"

    /** Hiçbir yol işe yaramadıysa false. */
    @Synchronized
    fun silence(ctx: Context): Boolean {
        val hinted = RcNotificationListener.instance?.let { l ->
            runCatching {
                l.requestListenerHints(HINT_HOST_DISABLE_CALL_EFFECTS)
                l.currentListenerHints and HINT_HOST_DISABLE_CALL_EFFECTS != 0
            }.getOrDefault(false)
        } ?: false
        return RingerHold(PhoneRinger(ctx)).quiet() || hinted
    }

    /** Susturulmamışsa etkisizdir. */
    @Synchronized
    fun restore(ctx: Context) {
        RcNotificationListener.instance?.let { l ->
            runCatching { if (l.currentListenerHints != 0) l.requestListenerHints(0) }
        }
        RingerHold(PhoneRinger(ctx)).restore()
    }

    private class PhoneRinger(ctx: Context) : Ringer {
        private val audio = ctx.getSystemService(AudioManager::class.java)
        private val notifications = ctx.getSystemService(NotificationManager::class.java)
        private val prefs = ctx.getSharedPreferences("agent", Context.MODE_PRIVATE)

        override var mode: Int
            get() = audio.ringerMode
            set(v) { audio.ringerMode = v }
        override val doNotDisturb
            get() = notifications.currentInterruptionFilter.let {
                it != NotificationManager.INTERRUPTION_FILTER_ALL && it != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
            }
        override var held: Boolean
            get() = prefs.getBoolean(HELD, false)
            set(v) { prefs.edit().putBoolean(HELD, v).commit() }
    }
}
