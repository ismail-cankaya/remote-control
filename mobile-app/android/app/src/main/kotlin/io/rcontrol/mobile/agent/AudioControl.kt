package io.rcontrol.mobile.agent

import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import android.os.SystemClock
import android.view.KeyEvent
import io.rcontrol.agent.device.AndroidMapping
import io.rcontrol.agent.device.MediaKey
import io.rcontrol.agent.device.PermissionDeniedException
import io.rcontrol.agent.device.RingerMode
import io.rcontrol.agent.device.Stream
import io.rcontrol.agent.device.StreamVolume

/** Ses akışları, zil kipi ve medya tuşları (`audio.*`, §5.7). Seviyeler 0–100. */
class AudioControl(private val ctx: Context) {
    private val am = ctx.getSystemService(AudioManager::class.java)
    private val nm = ctx.getSystemService(NotificationManager::class.java)

    private fun Stream.native() = when (this) {
        Stream.MEDIA -> AudioManager.STREAM_MUSIC
        Stream.RING -> AudioManager.STREAM_RING
        Stream.NOTIFICATION -> AudioManager.STREAM_NOTIFICATION
        Stream.ALARM -> AudioManager.STREAM_ALARM
        Stream.CALL -> AudioManager.STREAM_VOICE_CALL
    }

    fun streams(): List<StreamVolume> = Stream.entries.map { s ->
        StreamVolume(s, AndroidMapping.toPercent(am.getStreamVolume(s.native()), am.getStreamMaxVolume(s.native())))
    }

    fun setStream(s: Stream, v: Int) {
        val n = s.native()
        val idx = AndroidMapping.fromPercent(v, am.getStreamMaxVolume(n)).coerceAtLeast(am.getStreamMinVolume(n))
        try {
            am.setStreamVolume(n, idx, 0)
        } catch (e: SecurityException) {
            // Rahatsız Etmeyin açıkken zil/bildirim seviyesini değiştirmek politika izni ister.
            throw PermissionDeniedException("notification_policy")
        }
    }

    fun ringerMode(): RingerMode = AndroidMapping.ringerFrom(am.ringerMode)

    fun setRingerMode(m: RingerMode) {
        if (m == RingerMode.SILENT && !nm.isNotificationPolicyAccessGranted) {
            throw PermissionDeniedException("notification_policy")
        }
        try {
            am.ringerMode = AndroidMapping.ringerTo(m)
        } catch (e: SecurityException) {
            throw PermissionDeniedException("notification_policy")
        }
    }

    fun mediaKey(k: MediaKey) {
        val code = when (k) {
            MediaKey.PLAY_PAUSE -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
            MediaKey.NEXT -> KeyEvent.KEYCODE_MEDIA_NEXT
            MediaKey.PREVIOUS -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
            MediaKey.STOP -> KeyEvent.KEYCODE_MEDIA_STOP
        }
        val t = SystemClock.uptimeMillis()
        am.dispatchMediaKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0))
        am.dispatchMediaKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0))
    }
}
