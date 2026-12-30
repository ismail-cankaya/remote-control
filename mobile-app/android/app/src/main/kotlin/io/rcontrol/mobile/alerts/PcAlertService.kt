package io.rcontrol.mobile.alerts

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.os.IBinder
import android.text.format.Formatter
import android.util.Log
import io.rcontrol.agent.alerts.AlertStore
import io.rcontrol.agent.alerts.AlertSubscription
import io.rcontrol.agent.alerts.AlertWatcher
import io.rcontrol.agent.alerts.PcAlert
import io.rcontrol.agent.alerts.messagesRead
import io.rcontrol.mobile.KeystoreSealer
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import io.rcontrol.mobile.openBluetoothBridge

/**
 * Seçilen bilgisayarların uyarılarını dinleyen ön plan servisi (ADR-0050). Yalnız en az bir uyarı
 * açıkken çalışır; varsayılan kapalıdır.
 */
class PcAlertService : Service() {
    private val watchers = mutableMapOf<String, AlertWatcher>()
    private val network = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = synchronized(watchers) { watchers.values.forEach { it.wake() } }
    }
    private var listening = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            startForeground(NOTIFICATION_ID, ongoing(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } catch (e: IllegalStateException) { // sistem arka plandan yeniden başlatmaya izin vermedi
            Log.w("PcAlerts", "ön plana geçilemedi", e)
            stopSelf()
            return START_NOT_STICKY
        }
        val subs = store(this).list()
        if (subs.isEmpty()) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (!listening) {
            getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(network)
            listening = true
        }
        // Ayar değişmiş olabilir: hepsi yeni kayıtla baştan.
        synchronized(watchers) {
            watchers.values.forEach { it.stop() }
            watchers.clear()
            for (s in subs) {
                watchers[s.deviceId] = AlertWatcher(
                    s.deviceId, store(this), ::show, tunnel = { openBluetoothBridge(applicationContext, it) },
                ).also { it.start() }
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        synchronized(watchers) {
            watchers.values.forEach { it.stop() }
            watchers.clear()
        }
        if (listening) getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(network)
        super.onDestroy()
    }

    private fun show(sub: AlertSubscription, a: PcAlert) {
        if (a.kind == "message") return showMessage(sub, a)
        val (title, tag) = when (a.kind) {
            "disk" -> localized(
                R.string.alert_disk, listOf(a.label, "(${a.mount})").filter { it.isNotEmpty() }.joinToString(" "),
                Formatter.formatShortFileSize(this, a.freeBytes),
            ) to "disk${a.mount}"
            "battery" -> localized(R.string.alert_battery, a.percent) to "battery"
            "job" -> (
                if (a.exitCode == 0L) localized(R.string.alert_job, a.name)
                else localized(R.string.alert_job_code, a.name, a.exitCode)
            ) to "job${a.id}"
            "rule" -> {
                val action = localized(
                    when (a.action) {
                        "lock" -> R.string.rule_lock
                        "sleep" -> R.string.rule_sleep
                        "shutdown" -> R.string.rule_shutdown
                        "mute" -> R.string.rule_mute
                        "unmute" -> R.string.rule_unmute
                        else -> return
                    },
                )
                localized(if (a.failed) R.string.alert_rule_failed else R.string.alert_rule, action) to "rule${a.id}"
            }
            "clock" -> localized(
                if (a.forward) R.string.alert_clock_forward else R.string.alert_clock_back,
            ) to "clock"
            "ask" -> (
                if (a.name.isEmpty()) localized(R.string.alert_ask, a.account)
                else if (a.what == "task") localized(R.string.alert_ask_task, a.account, a.name)
                else if (a.what == "app") localized(R.string.alert_ask_new_app, a.account, a.name)
                else localized(R.string.alert_ask_app, a.account, a.name)
            ) to "ask${a.request}"
            "parent" -> when (a.what) {
                "reset" -> localized(R.string.alert_parent_reset)
                "closed" -> localized(R.string.alert_parent_closed, a.account)
                "off" -> localized(R.string.alert_parent_off, a.minutes)
                "account" -> localized(R.string.alert_parent_account, a.account)
                else -> return
            } to "parent${a.what}"
            "guard" -> localized(
                when (a.what) {
                    "stopped" -> R.string.alert_guard_stopped
                    "removed" -> R.string.alert_guard_removed
                    "inactive" -> R.string.alert_guard_inactive
                    "vpn" -> R.string.alert_guard_vpn
                    else -> R.string.alert_guard // motorun yeni sürümünün uyarısı
                },
            ) to "guard"
            "lock" -> when (a.what) {
                "ask" -> localized(R.string.alert_lock_ask, a.account)
                "on" -> localized(R.string.alert_lock_on)
                "open" -> localized(if (sub.phone) R.string.alert_lock_open_phone else R.string.alert_lock_open)
                "lost" -> localized(R.string.alert_lock_lost)
                "gone" -> localized(R.string.alert_lock_gone)
                else -> return
            } to if (a.what == "ask") "lockask" else "lock"
            else -> return // yeni ajanın bilinmeyen türü
        }
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ALERTS, localized(R.string.alert_channel), NotificationManager.IMPORTANCE_DEFAULT),
        )
        // Aynı uyarının yenisi eskisinin yerine geçer.
        nm.notify(
            "${sub.deviceId}/$tag", ALERT_ID,
            Notification.Builder(this, CHANNEL_ALERTS)
                .setSmallIcon(R.drawable.ic_stat_agent)
                .setContentTitle(title)
                .setContentText(sub.name)
                .setContentIntent(
                    when (a.kind) {
                        "ask", "parent" -> openBalance(this, sub.deviceId)
                        "guard" -> openGuard(this, sub.deviceId)
                        "lock" -> openLock(this, sub.deviceId)
                        else -> openApp(this)
                    },
                )
                .setAutoCancel(true)
                .build(),
        )
    }

    /** Okunmamış mesaj: bilgisayar başına tek bildirim. Kilit ekranında metin görünmez. */
    private fun showMessage(sub: AlertSubscription, a: PcAlert) {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_MESSAGES, localized(R.string.alert_message_channel), NotificationManager.IMPORTANCE_HIGH),
        )
        val head = if (a.count > 1) localized(R.string.alert_messages, a.count) else localized(R.string.alert_message)
        fun builder(text: String) = Notification.Builder(this, CHANNEL_MESSAGES)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(sub.name)
            .setContentText(text)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setContentIntent(openChat(this, sub.deviceId))
            .setAutoCancel(true)
        val text = if (a.text.isEmpty()) head else a.text
        nm.notify(
            messageTag(sub.deviceId), ALERT_ID,
            builder(text)
                .setStyle(Notification.BigTextStyle().bigText(text))
                .setSubText(if (a.count > 1 && a.text.isNotEmpty()) head else null)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(builder(head).build())
                .build(),
        )
        // Bildirim çizilirken konuşma okunmuş ya da uyarı kapatılmış olabilir.
        val now = store(this).get(sub.deviceId)
        if (now == null || now.messageId > a.messageId) nm.cancel(messageTag(sub.deviceId), ALERT_ID)
    }

    private fun ongoing(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL_SERVICE, localized(R.string.alert_service_channel), NotificationManager.IMPORTANCE_LOW),
        )
        return Notification.Builder(this, CHANNEL_SERVICE)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(localized(R.string.alert_service_title))
            .setContentIntent(openApp(this))
            .setOngoing(true)
            .build()
    }

    companion object {
        /** Konuşmayı açan Intent eylemi; veri: `rc-chat:<deviceId>`. */
        const val OPEN_CHAT = "io.rcontrol.mobile.OPEN_CHAT"
        /** Dijital denge bölümünü açan Intent eylemi; veri: `rc-balance:<deviceId>`. */
        const val OPEN_BALANCE = "io.rcontrol.mobile.OPEN_BALANCE"
        /** Güvenlik ağı bölümünü açan Intent eylemi; veri: `rc-guard:<deviceId>`. */
        const val OPEN_GUARD = "io.rcontrol.mobile.OPEN_GUARD"
        const val OPEN_LOCK = "io.rcontrol.mobile.OPEN_LOCK"
        val OPEN_ACTIONS = setOf(OPEN_CHAT, OPEN_BALANCE, OPEN_GUARD, OPEN_LOCK)
        private const val CHANNEL_MESSAGES = "pc_messages"
        private const val CHANNEL_ALERTS = "pc_alerts"
        private const val CHANNEL_SERVICE = "pc_alert_service"
        private const val NOTIFICATION_ID = 47804
        private const val ALERT_ID = 47805

        @Volatile
        private var store: AlertStore? = null

        fun store(ctx: Context): AlertStore = store ?: synchronized(this) {
            store ?: AlertStore(ctx.applicationContext.noBackupFilesDir.resolve("pc-alerts.bin"), KeystoreSealer).also { store = it }
        }

        /** Kayıtlara göre servisi başlatır, tazeler ya da durdurur. */
        fun refresh(ctx: Context) {
            val intent = Intent(ctx, PcAlertService::class.java)
            if (store(ctx).list().isEmpty()) {
                ctx.stopService(intent)
                return
            }
            try {
                ctx.startForegroundService(intent)
            } catch (e: IllegalStateException) { // arka plandan başlatılamadı; uygulama açılınca başlar
                Log.w("PcAlerts", "servis başlatılamadı", e)
            }
        }

        private fun messageTag(deviceId: String) = "$deviceId/message"

        /** Mesajlar okundu: bildirimi kaldırır. */
        fun messagesRead(ctx: Context, deviceId: String, upTo: Long) {
            store(ctx).messagesRead(deviceId, upTo)
            ctx.getSystemService(NotificationManager::class.java).cancel(messageTag(deviceId), ALERT_ID)
        }

        private fun openChat(ctx: Context, deviceId: String) = PendingIntent.getActivity(
            ctx, 0,
            // Veri, bilgisayarların Intent'lerini birbirinden ayırır.
            Intent(ctx, MainActivity::class.java).setAction(OPEN_CHAT).setData(Uri.fromParts("rc-chat", deviceId, null)),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun openBalance(ctx: Context, deviceId: String) = PendingIntent.getActivity(
            ctx, 0,
            Intent(ctx, MainActivity::class.java).setAction(OPEN_BALANCE).setData(Uri.fromParts("rc-balance", deviceId, null)),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun openGuard(ctx: Context, deviceId: String) = PendingIntent.getActivity(
            ctx, 0,
            Intent(ctx, MainActivity::class.java).setAction(OPEN_GUARD).setData(Uri.fromParts("rc-guard", deviceId, null)),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun openLock(ctx: Context, deviceId: String) = PendingIntent.getActivity(
            ctx, 0,
            Intent(ctx, MainActivity::class.java).setAction(OPEN_LOCK).setData(Uri.fromParts("rc-lock", deviceId, null)),
            PendingIntent.FLAG_IMMUTABLE,
        )

        private fun openApp(ctx: Context) =
            PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    }
}
