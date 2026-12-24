package io.rcontrol.mobile.agent

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized

/**
 * "Telefonumu bul" (ADR-0054): alarm kanalından, telefonun kendi hoparlöründen en yüksek sesle çalar;
 * zil sessizdeyken de duyulur. Kilit açılınca, bildirimdeki düğmeyle ya da iki dakika sonra susar.
 */
object PhoneRinger {
    private const val CHANNEL = "find"
    private const val NOTIFICATION_ID = 47813
    private const val MAX_MS = 120_000L
    private const val SAVED = "findAlarmVolume"
    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var receiver: BroadcastReceiver? = null
    private var app: Context? = null

    val ringing: Boolean @Synchronized get() = player != null

    @Synchronized
    fun start(context: Context, by: String) {
        if (player != null) return
        val ctx = context.applicationContext
        val am = ctx.getSystemService(AudioManager::class.java)
        val p = open(ctx, am)
        app = ctx
        player = p
        try {
            // Süreç çalarken ölürse eski düzey kaybolmasın: [restoreVolume] sonraki açılışta geri koyar.
            val prefs = prefs(ctx)
            if (!prefs.contains(SAVED)) prefs.edit().putInt(SAVED, am.getStreamVolume(AudioManager.STREAM_ALARM)).commit()
            am.setStreamVolume(AudioManager.STREAM_ALARM, am.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0)
            p.start()
        } catch (e: RuntimeException) {
            stop()
            throw e
        }
        ctx.getSystemService(Vibrator::class.java).vibrate(
            VibrationEffect.createWaveform(longArrayOf(0, 800, 600), 0),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
        )
        receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) = stop()
        }.also { ctx.registerReceiver(it, IntentFilter(Intent.ACTION_USER_PRESENT)) }
        notify(ctx, by)
        main.postDelayed(timeout, MAX_MS)
    }

    @Synchronized
    fun stop() {
        val ctx = app ?: return
        main.removeCallbacks(timeout)
        player?.run {
            runCatching { stop() }
            release()
        }
        player = null
        receiver?.let { runCatching { ctx.unregisterReceiver(it) } }
        receiver = null
        ctx.getSystemService(Vibrator::class.java).cancel()
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        restoreVolume(ctx)
        app = null
    }

    /** Çalmadan önceki alarm düzeyini geri koyar. */
    @Synchronized
    fun restoreVolume(ctx: Context) {
        val prefs = prefs(ctx)
        val v = prefs.getInt(SAVED, -1)
        if (v < 0) return
        runCatching { ctx.getSystemService(AudioManager::class.java).setStreamVolume(AudioManager.STREAM_ALARM, v, 0) }
        prefs.edit().remove(SAVED).apply()
    }

    private val timeout = Runnable { stop() }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("agent", Context.MODE_PRIVATE)

    /** Alarm sesi yoksa (silinmiş dosya) zil sesiyle dener. */
    private fun open(ctx: Context, am: AudioManager): MediaPlayer {
        var last: Exception? = null
        for (type in listOf(RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_RINGTONE, RingtoneManager.TYPE_NOTIFICATION)) {
            val uri = RingtoneManager.getActualDefaultRingtoneUri(ctx, type) ?: RingtoneManager.getDefaultUri(type) ?: continue
            val p = MediaPlayer()
            try {
                p.setAudioAttributes(
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build(),
                )
                p.setDataSource(ctx, uri)
                p.isLooping = true
                p.setWakeMode(ctx, PowerManager.PARTIAL_WAKE_LOCK)
                p.prepare()
                am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                    .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }?.let(p::setPreferredDevice)
                return p
            } catch (e: Exception) {
                p.release()
                last = e
            }
        }
        throw IllegalStateException("çalınacak ses yok", last)
    }

    private fun notify(ctx: Context, by: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, ctx.localized(R.string.find_channel), NotificationManager.IMPORTANCE_HIGH).apply {
                setSound(null, null)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
        val stop = PendingIntent.getService(
            ctx, 3, Intent(ctx, AgentService::class.java).setAction(AgentService.ACTION_STOP_RING), PendingIntent.FLAG_IMMUTABLE,
        )
        nm.notify(
            NOTIFICATION_ID,
            Notification.Builder(ctx, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_agent)
                .setContentTitle(ctx.localized(R.string.find_title))
                .setContentText(ctx.localized(R.string.find_text, by))
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setContentIntent(stop)
                .setDeleteIntent(stop)
                .addAction(Notification.Action.Builder(null, ctx.localized(R.string.find_stop), stop).build())
                .build(),
        )
    }
}
