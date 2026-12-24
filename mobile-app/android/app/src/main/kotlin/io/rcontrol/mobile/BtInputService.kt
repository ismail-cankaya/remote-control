package io.rcontrol.mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log

/**
 * Bluetooth klavye bağlıyken uygulama arkadayken de kaydın kalmasını sağlayan ön plan servisi
 * (ADR-0092). Girdiyi [BluetoothInputChannel] yollar; bildirimde sayfa tuşları ve kesme vardır.
 */
class BtInputService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        running = this
        when (intent?.action) {
            null -> Unit
            else -> onAction?.invoke(intent.action!!)
        }
        if (name == null) stopSelf()
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        onAction?.invoke(DISCONNECT)
        stopSelf()
    }

    override fun onDestroy() {
        if (running === this) running = null
        super.onDestroy()
    }

    private fun action(label: Int, action: String): Notification.Action = Notification.Action.Builder(
        null, localized(label),
        PendingIntent.getService(
            this, action.hashCode(), Intent(this, BtInputService::class.java).setAction(action), PendingIntent.FLAG_IMMUTABLE,
        ),
    ).build()

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.bt_input_channel), NotificationManager.IMPORTANCE_LOW),
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(localized(R.string.bt_input_title, name.orEmpty()))
            .setContentText(localized(R.string.bt_input_text))
            .setContentIntent(
                PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE),
            )
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .apply { if (Build.VERSION.SDK_INT >= 31) setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE) }
            .addAction(action(R.string.bt_input_previous, PREVIOUS))
            .addAction(action(R.string.bt_input_next, NEXT))
            .addAction(action(R.string.bt_input_disconnect, DISCONNECT))
            .build()
    }

    /** Yalnız ana iş parçacığından kullanılır. */
    companion object {
        const val PREVIOUS = "io.rcontrol.mobile.BT_PREVIOUS"
        const val NEXT = "io.rcontrol.mobile.BT_NEXT"
        const val DISCONNECT = "io.rcontrol.mobile.BT_DISCONNECT"
        private const val CHANNEL = "bt_input"
        private const val NOTIFICATION_ID = 47811

        /** `startForeground` çağırmış servis. */
        private var running: BtInputService? = null
        val active get() = running != null

        /** Bağlı bilgisayarın adı; null: servis istenmiyor. */
        private var name: String? = null

        /** Bildirimdeki düğmeler. */
        var onAction: ((String) -> Unit)? = null

        fun start(ctx: Context, computer: String) {
            if (name == computer) return
            name = computer
            try {
                ctx.startForegroundService(Intent(ctx, BtInputService::class.java))
            } catch (e: IllegalStateException) { // uygulama arkada (Android 12+)
                Log.w("BtInput", "servis başlatılamadı", e)
                name = null
            }
        }

        fun stop() {
            name = null
            // Daha başlamamışsa `startForeground`dan sonra kendisi biter.
            running?.stopSelf()
        }
    }
}
