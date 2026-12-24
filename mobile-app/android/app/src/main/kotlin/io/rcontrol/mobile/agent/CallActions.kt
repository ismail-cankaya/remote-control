package io.rcontrol.mobile.agent

import android.Manifest
import android.annotation.SuppressLint
import android.app.ActivityOptions
import android.app.PendingIntent
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.service.notification.StatusBarNotification
import android.telecom.TelecomManager
import android.util.Log
import io.rcontrol.agent.calls.CallAction

/**
 * Çalan aramayı yanıtlar ya da reddeder (ADR-0091). Önce arama bildiriminin kendi düğmesi (Android
 * 12+ arama biçimi; WhatsApp gibi uygulamalarda da çalışır), o yoksa ve izin verilmişse telefon
 * uygulamasının araması için Android'in arama hizmeti.
 */
object CallActions {
    val PERMISSION: String = Manifest.permission.ANSWER_PHONE_CALLS

    @Suppress("DEPRECATION")
    private fun button(extras: Bundle?, a: CallAction): PendingIntent? = runCatching {
        extras?.getParcelable<PendingIntent>(if (a == CallAction.ANSWER) "android.answerIntent" else "android.declineIntent")
    }.getOrNull()

    private fun telecom(ctx: Context, packageName: String): TelecomManager? {
        if (ctx.checkSelfPermission(PERMISSION) != PackageManager.PERMISSION_GRANTED) return null
        return ctx.getSystemService(TelecomManager::class.java)?.takeIf { it.defaultDialerPackage == packageName }
    }

    /** Bu arama için yapılabilenler. */
    fun of(ctx: Context, sbn: StatusBarNotification): Set<CallAction> {
        val byPhone = telecom(ctx, sbn.packageName) != null
        return CallAction.entries.filterTo(LinkedHashSet()) { byPhone || button(sbn.notification.extras, it) != null }
    }

    /** İstek iletildiyse true; aramanın sonucu bildirimin değişmesinden anlaşılır. */
    @SuppressLint("MissingPermission") // telecom() denetler
    fun perform(ctx: Context, sbn: StatusBarNotification, a: CallAction): Boolean = try {
        val p = button(sbn.notification.extras, a)
        val t = telecom(ctx, sbn.packageName)
        when {
            p != null -> {
                p.send(ctx, 0, null, null, null, null, options())
                true
            }
            t == null -> false
            a == CallAction.ANSWER -> {
                @Suppress("DEPRECATION") t.acceptRingingCall()
                true
            }
            else -> @Suppress("DEPRECATION") t.endCall()
        }
    } catch (e: Exception) { // PendingIntent.CanceledException, SecurityException
        Log.w("CallActions", "arama işlemi yapılamadı: ${e.javaClass.simpleName}")
        false
    }

    /** Düğme bir arama ekranı açıyorsa arka plandan açılabilsin (Android 14+). */
    private fun options(): Bundle? = if (Build.VERSION.SDK_INT >= 34) {
        ActivityOptions.makeBasic()
            .setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED).toBundle()
    } else {
        null
    }
}
