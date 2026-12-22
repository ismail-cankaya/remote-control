package io.rcontrol.mobile

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import io.rcontrol.agent.audio.PcAudioSession
import io.rcontrol.agent.audio.PcAudioStatus
import io.rcontrol.agent.audio.PcAudioTarget
import io.rcontrol.agent.audio.PcmFormat
import io.rcontrol.agent.audio.PcmSink

/**
 * Bilgisayarın sesini telefonda çalar. Başka uygulama sesi alırsa (arama, müzik) dinleme biter;
 * kısa kesmede (bildirim, yol tarifi) ses kısılır. Kulaklık çıkınca durur. Ana iş parçacığından
 * kullanılır; [onStatus] başka iş parçacığından gelebilir.
 */
class PcAudioPlayer(
    private val context: Context,
    target: PcAudioTarget,
    private val onStatus: (PcAudioStatus) -> Unit,
) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var gain = 1f

    @Volatile
    private var track: AudioTrack? = null
    private var released = true

    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()

    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(attributes)
        .setOnAudioFocusChangeListener({ change ->
            when (change) {
                AudioManager.AUDIOFOCUS_LOSS -> stop()
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> volume(0f)
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> volume(0.2f)
                AudioManager.AUDIOFOCUS_GAIN -> volume(1f)
            }
        }, main)
        .build()

    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) = stop()
    }

    private val session = PcAudioSession(target, BUFFER_MS, ::openTrack, { s ->
        if (s is PcAudioStatus.Failed || s == PcAudioStatus.Stopped) main.post(::release)
        onStatus(s)
    })

    fun start() {
        released = false
        context.registerReceiver(noisy, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
        audio.requestAudioFocus(focus)
        session.start()
    }

    fun stop() {
        session.stop()
        release()
    }

    private fun release() {
        if (released) return
        released = true
        audio.abandonAudioFocusRequest(focus)
        context.unregisterReceiver(noisy)
    }

    private fun volume(v: Float) {
        gain = v
        runCatching { track?.setVolume(v) }
    }

    private fun openTrack(f: PcmFormat): PcmSink {
        val channels = if (f.channels == 2) AudioFormat.CHANNEL_OUT_STEREO else AudioFormat.CHANNEL_OUT_MONO
        val min = AudioTrack.getMinBufferSize(f.sampleRate, channels, AudioFormat.ENCODING_PCM_16BIT)
        val t = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(
                AudioFormat.Builder().setSampleRate(f.sampleRate).setChannelMask(channels)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT).build(),
            )
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
            .setBufferSizeInBytes(maxOf(min, 40 * f.bytesPerMs))
            .build()
        t.setVolume(gain)
        t.play()
        track = t
        return object : PcmSink {
            override fun write(chunk: ByteArray) {
                val n = t.write(chunk, 0, chunk.size)
                check(n >= 0) { "AudioTrack.write $n" }
            }

            override fun close() {
                if (track === t) track = null
                runCatching { t.pause() }
                t.release()
            }
        }
    }

    private companion object {
        const val BUFFER_MS = 100
    }
}
