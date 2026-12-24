package io.rcontrol.mobile.agent

import android.app.Notification
import android.app.Person
import android.content.Context
import android.media.AudioManager
import android.os.Bundle
import android.service.notification.NotificationListenerService.Ranking
import android.service.notification.StatusBarNotification
import io.rcontrol.agent.calls.CallAction
import io.rcontrol.agent.calls.CallHub
import io.rcontrol.agent.calls.CallNotice
import io.rcontrol.agent.calls.CallPort
import io.rcontrol.agent.calls.CallSettings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

/**
 * Gelen aramanın Android ucu (ADR-0060): süreç boyunca tek [CallHub] ve bildirimden okuma. Rehber
 * ve arama kaydı kullanılmaz; arayan günlüğe yazılmaz, saklanmaz.
 */
object PhoneCalls {
    /** `Notification.FLAG_FSI_REQUESTED_BUT_DENIED` (Android 14, gizli): tam ekran istedi, izni yok. */
    private const val FLAG_FULL_SCREEN_DENIED = 0x4000

    @Volatile
    private var hub: CallHub? = null

    fun hub(ctx: Context): CallHub = hub ?: synchronized(this) {
        hub ?: CallHub(Port(ctx.applicationContext), ctx.packageName, CoroutineScope(SupervisorJob() + Dispatchers.IO))
            .also { hub = it }
    }

    private class Port(private val ctx: Context) : CallPort {
        private val prefs = AgentPrefs(ctx)
        override fun settings() = CallSettings(prefs.callSharing, prefs.mutedNotificationApps, prefs.callActions)
        override fun active() = runCatching { RcNotificationListener.instance?.activeCalls() }.getOrNull().orEmpty()
        override fun silence() = CallSilencer.silence(ctx)
        override fun act(key: String, action: CallAction) = runCatching { RcNotificationListener.instance?.actOnCall(key, action) }.getOrNull() ?: false
        override fun restore() = CallSilencer.restore(ctx)
    }

    @Suppress("DEPRECATION")
    fun read(ctx: Context, sbn: StatusBarNotification, ranking: Ranking?): CallNotice {
        val n = sbn.notification
        val x = n.extras ?: Bundle.EMPTY
        fun text(k: String) = x.getCharSequence(k)?.toString()?.takeIf { it.isNotBlank() }
        val mode = ctx.getSystemService(AudioManager::class.java).mode
        return CallNotice(
            key = sbn.key,
            packageName = sbn.packageName,
            app = PhoneNotifications.label(ctx, sbn.packageName, x),
            caller = runCatching { x.getParcelable<Person>("android.callPerson") }.getOrNull()
                ?.name?.toString()?.takeIf { it.isNotBlank() }
                ?: text(Notification.EXTRA_TITLE) ?: text(Notification.EXTRA_TEXT).orEmpty(),
            timeMs = sbn.postTime,
            category = n.category,
            callType = if (x.containsKey("android.callType")) x.getInt("android.callType") else null,
            fullScreen = n.fullScreenIntent != null || n.flags and FLAG_FULL_SCREEN_DENIED != 0,
            chronometer = x.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER),
            inCall = mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION,
            secret = n.visibility == Notification.VISIBILITY_SECRET ||
                ranking?.lockscreenVisibilityOverride == Notification.VISIBILITY_SECRET,
            groupSummary = n.flags and Notification.FLAG_GROUP_SUMMARY != 0,
            actions = CallActions.of(ctx, sbn),
        )
    }
}
