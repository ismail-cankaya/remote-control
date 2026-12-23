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
import android.os.IBinder
import android.text.format.Formatter
import android.util.Log
import io.rcontrol.agent.alerts.AlertStore
import io.rcontrol.agent.alerts.AlertSubscription
import io.rcontrol.agent.alerts.AlertWatcher
import io.rcontrol.agent.alerts.PcAlert
import io.rcontrol.mobile.KeystoreSealer
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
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
        val (title, tag) = when (a.kind) {
            "disk" -> getString(
                R.string.alert_disk, listOf(a.label, "(${a.mount})").filter { it.isNotEmpty() }.joinToString(" "),
                Formatter.formatShortFileSize(this, a.freeBytes),
            ) to "disk${a.mount}"
            "battery" -> getString(R.string.alert_battery, a.percent) to "battery"
            "job" -> (
                if (a.exitCode == 0L) getString(R.string.alert_job, a.name)
                else getString(R.string.alert_job_code, a.name, a.exitCode)
            ) to "job${a.id}"
            "rule" -> {
                val action = getString(
                    when (a.action) {
                        "lock" -> R.string.rule_lock
                        "sleep" -> R.string.rule_sleep
                        "shutdown" -> R.string.rule_shutdown
                        "mute" -> R.string.rule_mute
                        "unmute" -> R.string.rule_unmute
                        else -> return
                    },
                )
                getString(if (a.failed) R.string.alert_rule_failed else R.string.alert_rule, action) to "rule${a.id}"
            }
            else -> return // yeni ajanın bilinmeyen türü
        }
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ALERTS, getString(R.string.alert_channel), NotificationManager.IMPORTANCE_DEFAULT),
        )
        // Aynı uyarının yenisi eskisinin yerine geçer.
        nm.notify(
            "${sub.deviceId}/$tag", ALERT_ID,
            Notification.Builder(this, CHANNEL_ALERTS)
                .setSmallIcon(R.drawable.ic_stat_agent)
                .setContentTitle(title)
                .setContentText(sub.name)
                .setContentIntent(openApp(this))
                .setAutoCancel(true)
                .build(),
        )
    }

    private fun ongoing(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL_SERVICE, getString(R.string.alert_service_channel), NotificationManager.IMPORTANCE_LOW),
        )
        return Notification.Builder(this, CHANNEL_SERVICE)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(getString(R.string.alert_service_title))
            .setContentIntent(openApp(this))
            .setOngoing(true)
            .build()
    }

    companion object {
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

        private fun openApp(ctx: Context) =
            PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    }
}
