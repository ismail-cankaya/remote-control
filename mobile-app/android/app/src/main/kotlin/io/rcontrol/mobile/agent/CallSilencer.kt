package io.rcontrol.mobile.agent

import android.content.Context
import android.media.AudioManager
import android.service.notification.NotificationListenerService.HINT_HOST_DISABLE_CALL_EFFECTS

/**
 * Çalan zili susturur ve eski durumu geri koyar (ADR-0060 §4). Sisteme "arama sesini kapat" isteği
 * verilir; uyup uymadığı anlaşılamadığı için zil kipi de geçici değişir: Rahatsız Etmeyin erişimi
 * varsa sessiz, yoksa izin istemeyen titreşim.
 */
object CallSilencer {
    private const val BEFORE = "callRingerBefore"
    private const val SET = "callRingerSet"

    /** Hiçbir yol işe yaramadıysa false. */
    @Synchronized
    fun silence(ctx: Context): Boolean {
        val hinted = RcNotificationListener.instance?.let { l ->
            runCatching {
                l.requestListenerHints(HINT_HOST_DISABLE_CALL_EFFECTS)
                l.currentListenerHints and HINT_HOST_DISABLE_CALL_EFFECTS != 0
            }.getOrDefault(false)
        } ?: false
        val am = ctx.getSystemService(AudioManager::class.java)
        val before = am.ringerMode
        // Süreç susturulmuşken ölürse eski kip kaybolmasın: önce yazılır.
        val p = prefs(ctx)
        if (!p.contains(BEFORE)) p.edit().putInt(BEFORE, before).commit()
        for (mode in listOf(AudioManager.RINGER_MODE_SILENT, AudioManager.RINGER_MODE_VIBRATE)) {
            if (before <= mode) break // zaten bu kadar sessiz (SILENT 0, VIBRATE 1, NORMAL 2)
            if (runCatching { am.ringerMode = mode }.isSuccess && am.ringerMode != before) break
        }
        p.edit().putInt(SET, am.ringerMode).commit()
        return hinted || am.ringerMode != AudioManager.RINGER_MODE_NORMAL
    }

    /** Susturulmamışsa etkisizdir. Kipi bu arada kullanıcı değiştirdiyse onunki kalır. */
    @Synchronized
    fun restore(ctx: Context) {
        RcNotificationListener.instance?.let { l ->
            runCatching { if (l.currentListenerHints != 0) l.requestListenerHints(0) }
        }
        val p = prefs(ctx)
        if (!p.contains(BEFORE)) return
        val am = ctx.getSystemService(AudioManager::class.java)
        val before = p.getInt(BEFORE, AudioManager.RINGER_MODE_NORMAL)
        // SET yoksa süreç kipi değiştirirken ölmüştür.
        if (before != am.ringerMode && am.ringerMode == p.getInt(SET, am.ringerMode)) {
            // Olmazsa (erişim bu arada geri alındı) kayıt durur, sonraki eşitlemede yeniden denenir.
            if (runCatching { am.ringerMode = before }.isFailure) return
        }
        p.edit().remove(BEFORE).remove(SET).commit()
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("agent", Context.MODE_PRIVATE)
}
