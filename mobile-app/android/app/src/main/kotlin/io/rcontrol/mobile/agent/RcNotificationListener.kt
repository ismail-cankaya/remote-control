package io.rcontrol.mobile.agent

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.rcontrol.agent.calls.CallNotice
import io.rcontrol.agent.notify.ActionFailure
import io.rcontrol.agent.notify.NotificationHub
import io.rcontrol.agent.notify.NotificationPort
import io.rcontrol.agent.notify.NotificationSettings
import io.rcontrol.agent.notify.PhoneAction
import io.rcontrol.agent.notify.PhoneNotification
import io.rcontrol.agent.notify.clip
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import java.io.ByteArrayOutputStream
import java.util.concurrent.ConcurrentHashMap

/**
 * Bildirim yansıtmanın Android ucu (ADR-0039). Sistem, kullanıcı bildirim erişimi verince bu
 * hizmeti kendisi bağlar; ajan kapalı olsa da çağrılabilir. Süzme ve abonelik [NotificationHub]'da;
 * burada içerik günlüğe yazılmaz ve saklanmaz.
 */
class RcNotificationListener : NotificationListenerService() {
    override fun onListenerConnected() {
        instance = this
        PhoneNotifications.hub(this).refresh()
        PhoneCalls.hub(this).refresh()
        PermissionWatcher.notifyChanged()
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
        PhoneNotifications.hub(this).refresh() // liste boşalır
        PhoneCalls.hub(this).refresh()
        PermissionWatcher.notifyChanged()
    }

    /** Rahatsız Etmeyin bitti: arama sırasında başladıysa bekletilen zil kipi şimdi geri gelir. */
    override fun onInterruptionFilterChanged(interruptionFilter: Int) = PhoneCalls.hub(this).refresh()

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification, rankingMap: RankingMap) {
        if (AgentPrefs(this).callSharing) {
            val calls = PhoneCalls.hub(this)
            readCall(sbn, rankingMap)?.let(calls::posted) ?: calls.removed(sbn.key)
        }
        // Paylaşım kapalıyken bildirim okunmaz bile.
        if (!AgentPrefs(this).notificationSharing) return
        val hub = PhoneNotifications.hub(this)
        read(sbn, rankingMap)?.let(hub::posted) ?: hub.removed(sbn.key)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        PhoneNotifications.hub(this).removed(sbn.key)
        PhoneCalls.hub(this).removed(sbn.key)
    }

    internal fun active(): List<PhoneNotification> {
        val ranking = currentRanking ?: return emptyList()
        return activeNotifications.orEmpty().mapNotNull { read(it, ranking) }
    }

    internal fun activeCalls(): List<CallNotice> {
        val ranking = currentRanking ?: return emptyList()
        return activeNotifications.orEmpty().mapNotNull { readCall(it, ranking) }
    }

    /** Aramayı yanıtlar ya da reddeder; bildirimi kalkmışsa false. */
    internal fun actOnCall(key: String, action: io.rcontrol.agent.calls.CallAction): Boolean =
        activeNotifications.orEmpty().firstOrNull { it.key == key }?.let { CallActions.perform(this, it, action) } ?: false

    private fun readCall(sbn: StatusBarNotification, map: RankingMap): CallNotice? =
        runCatching { PhoneCalls.read(this, sbn, Ranking().takeIf { map.getRanking(sbn.key, it) }) }.getOrNull()

    /** Uygulamanın bozuk ya da açılamayan ek verisi (BadParcelableException) yalnız onu atlatır. */
    private fun read(sbn: StatusBarNotification, map: RankingMap): PhoneNotification? =
        runCatching { convert(sbn, map) }.getOrNull()

    private fun convert(sbn: StatusBarNotification, map: RankingMap): PhoneNotification {
        val n = sbn.notification
        val x = n.extras ?: Bundle.EMPTY
        val r = Ranking().takeIf { map.getRanking(sbn.key, it) }
        fun has(flag: Int) = n.flags and flag != 0
        return PhoneNotification(
            key = sbn.key,
            packageName = sbn.packageName,
            app = PhoneNotifications.label(this, sbn.packageName, x),
            title = x.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty(),
            text = text(x),
            timeMs = sbn.postTime,
            silent = r != null && r.importance < NotificationManager.IMPORTANCE_DEFAULT,
            clearable = sbn.isClearable,
            secret = n.visibility == Notification.VISIBILITY_SECRET ||
                r?.lockscreenVisibilityOverride == Notification.VISIBILITY_SECRET,
            ongoing = sbn.isOngoing || has(Notification.FLAG_FOREGROUND_SERVICE),
            groupSummary = has(Notification.FLAG_GROUP_SUMMARY),
            media = x.containsKey(Notification.EXTRA_MEDIA_SESSION),
            category = n.category,
            alertOnce = has(Notification.FLAG_ONLY_ALERT_ONCE),
            actions = n.actions.orEmpty().mapIndexedNotNull { i, a ->
                val reply = freeForm(a) != null
                when {
                    a.actionIntent == null || a.isContextual -> null
                    // Metin ister ama serbest yazı almaz (yalnız hazır seçenekler).
                    !reply && !a.remoteInputs.isNullOrEmpty() -> null
                    // Telefonda ekran açar; bilgisayardan basmanın yararı yok.
                    !reply && Build.VERSION.SDK_INT >= 31 && a.actionIntent.isActivity -> null
                    else -> PhoneAction(i, a.title?.toString().orEmpty(), reply)
                }
            },
        )
    }

    /** Serbest metin alan giriş; düğme yanıt istemiyorsa null. */
    private fun freeForm(a: Notification.Action): RemoteInput? = a.remoteInputs?.firstOrNull { it.allowFreeFormInput }

    /** Uygulamanın kendi düğmesini çalıştırır; metin yalnız o uygulamaya gider. */
    internal fun act(key: String, action: PhoneAction, text: String?): ActionFailure? {
        val a = activeNotifications.orEmpty().firstOrNull { it.key == key }?.notification?.actions?.getOrNull(action.index)
        if (a == null || clip(a.title?.toString().orEmpty(), 128) != action.label) return ActionFailure.GONE
        if (Build.VERSION.SDK_INT >= 31 && a.isAuthenticationRequired &&
            getSystemService(KeyguardManager::class.java).isDeviceLocked
        ) {
            return ActionFailure.LOCKED
        }
        val fill = Intent()
        if (action.reply) {
            val input = freeForm(a) ?: return ActionFailure.GONE
            RemoteInput.addResultsToIntent(a.remoteInputs, fill, Bundle().apply { putCharSequence(input.resultKey, text) })
            RemoteInput.setResultsSource(fill, RemoteInput.SOURCE_FREE_FORM_INPUT)
        }
        return try {
            a.actionIntent.send(this, 0, fill)
            null
        } catch (_: PendingIntent.CanceledException) {
            ActionFailure.GONE
        }
    }

    private fun text(x: Bundle): String {
        for (k in listOf(Notification.EXTRA_BIG_TEXT, Notification.EXTRA_TEXT)) {
            x.getCharSequence(k)?.toString()?.takeIf { it.isNotBlank() }?.let { return it }
        }
        return x.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.joinToString("\n").orEmpty()
    }

    companion object {
        /** Bağlı dinleyici; erişim yoksa null. */
        @Volatile
        var instance: RcNotificationListener? = null
            private set

        fun component(ctx: Context) = ComponentName(ctx, RcNotificationListener::class.java)

        fun accessGranted(ctx: Context): Boolean =
            ctx.getSystemService(NotificationManager::class.java).isNotificationListenerAccessGranted(component(ctx))

        /** Erişim verilmiş ama hizmet bağlı değilse (ör. uygulama güncellendi) yeniden bağlanmayı ister. */
        fun ensureBound(ctx: Context) {
            if (instance == null && accessGranted(ctx)) runCatching { requestRebind(component(ctx)) }
        }
    }
}

/** Süreç boyunca tek [NotificationHub]; hizmet ve ajan birbirinden bağımsız başlayıp durur. */
object PhoneNotifications {
    @Volatile
    private var hub: NotificationHub? = null
    private val labels = ConcurrentHashMap<String, String>()

    fun hub(ctx: Context): NotificationHub = hub ?: synchronized(this) {
        hub ?: NotificationHub(
            Port(ctx.applicationContext), ctx.packageName, CoroutineScope(SupervisorJob() + Dispatchers.IO),
        ).also { hub = it }
    }

    private class Port(private val ctx: Context) : NotificationPort {
        private val prefs = AgentPrefs(ctx)
        override fun settings() = NotificationSettings(prefs.notificationSharing, prefs.mutedNotificationApps, prefs.notificationActions)
        override fun active() = runCatching { RcNotificationListener.instance?.active() }.getOrNull().orEmpty()
        override fun cancel(key: String) {
            runCatching { RcNotificationListener.instance?.cancelNotification(key) }
        }

        override fun act(key: String, action: PhoneAction, text: String?): ActionFailure? =
            runCatching { (RcNotificationListener.instance ?: return ActionFailure.GONE).act(key, action, text) }
                .getOrDefault(ActionFailure.GONE)

        override fun icon(packageName: String): ByteArray? = runCatching {
            val d = ctx.packageManager.getApplicationIcon(packageName)
            val b = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
            d.setBounds(0, 0, ICON_PX, ICON_PX)
            d.draw(Canvas(b))
            ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        }.getOrNull()
    }

    /** Uygulama adı; paket görünmüyorsa bildirimin taşıdığı bilgiden, o da yoksa paket adı. */
    @Suppress("DEPRECATION")
    fun label(ctx: Context, packageName: String, extras: Bundle): String = labels[packageName] ?: run {
        val pm = ctx.packageManager
        val info = runCatching { pm.getApplicationInfo(packageName, 0) }.getOrNull()
            ?: runCatching { extras.getParcelable<ApplicationInfo>("android.appInfo") }.getOrNull()
        val name = info?.let { runCatching { pm.getApplicationLabel(it).toString() }.getOrNull() }
        name?.also { labels[packageName] = it } ?: packageName
    }

    data class App(val packageName: String, val label: String, val muted: Boolean)

    /** Telefondaki uygulama listesi: başlatıcıda görünenler ve kapatılmış olanlar, ada göre. */
    fun apps(ctx: Context): List<App> {
        val pm = ctx.packageManager
        val muted = AgentPrefs(ctx).mutedNotificationApps
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val names = pm.queryIntentActivities(launcher, 0).map { it.activityInfo.packageName }
        val active = RcNotificationListener.instance?.let { l -> runCatching { l.active().map { it.packageName } }.getOrNull() }.orEmpty()
        return (names + active + muted).distinct().filter { it != ctx.packageName }
            .map { App(it, label(ctx, it, Bundle.EMPTY), it in muted) }
            .sortedWith { a, b -> java.text.Collator.getInstance().compare(a.label, b.label) }
    }

    private const val ICON_PX = 64
}
