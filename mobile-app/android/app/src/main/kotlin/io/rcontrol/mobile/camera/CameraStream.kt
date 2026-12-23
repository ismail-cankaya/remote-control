package io.rcontrol.mobile.camera

import android.content.Context
import android.graphics.Matrix
import android.util.Log
import io.rcontrol.agent.camera.CameraConfig
import io.rcontrol.agent.camera.CameraException
import io.rcontrol.agent.camera.CameraListener
import io.rcontrol.agent.camera.CameraMedia
import io.rcontrol.agent.camera.CameraPort
import io.rcontrol.agent.camera.CameraResolution
import io.rcontrol.agent.camera.Facing
import io.rcontrol.agent.screen.DisplaySize
import io.rcontrol.agent.screen.Ice
import io.rcontrol.agent.screen.StreamListener
import io.rcontrol.mobile.screen.WebRtcStream
import io.rcontrol.mobile.screen.WebRtcStream.Companion.await
import io.rcontrol.mobile.screen.WebRtcStream.Companion.awaitSdp
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.webrtc.Camera2Enumerator
import org.webrtc.CameraVideoCapturer
import org.webrtc.CapturerObserver
import org.webrtc.MediaConstraints
import org.webrtc.PeerConnection
import org.webrtc.RtpTransceiver
import org.webrtc.SessionDescription
import org.webrtc.SurfaceTextureHelper
import org.webrtc.TextureBufferImpl
import org.webrtc.VideoFrame
import org.webrtc.VideoSource
import java.util.UUID

/** Telefonun kameraları (ADR-0061): Camera2 üzerinden WebRTC yayını; ses yoktur. */
class AndroidCameraPort(private val ctx: Context) : CameraPort {
    @Volatile
    private var known: Map<Facing, String> = emptyMap()

    override fun facings(): Set<Facing> = cameras().keys

    /** Kamera listesi değişmez; servis yanıt vermezse sonra yeniden okunur. */
    internal fun cameras(): Map<Facing, String> {
        if (known.isNotEmpty()) return known
        val e = Camera2Enumerator(ctx)
        val names = runCatching { e.deviceNames.toList() }.getOrDefault(emptyList())
        return buildMap {
            names.firstOrNull { e.isFrontFacing(it) }?.let { put(Facing.FRONT, it) }
            names.firstOrNull { e.isBackFacing(it) }?.let { put(Facing.BACK, it) }
        }.also { known = it }
    }

    override suspend fun open(c: CameraConfig, l: CameraListener): CameraMedia {
        // İptal withContext'in dönüşüne denk gelirse sonuç atılır: açılan kamera yine de kapatılır.
        var made: CameraStream? = null
        return try {
            withContext(Dispatchers.IO) { CameraStream.open(ctx, cameras(), c, l).also { made = it } }
        } catch (t: Throwable) {
            withContext(NonCancellable + Dispatchers.IO) { made?.close() }
            throw t
        }
    }
}

/**
 * Süren kamera yayını. Kareler gönderilmeden önce düzeltilir (telefonun duruşu + elle döndürme):
 * alıcı ve sanal kamera döndürme bilgisiyle uğraşmaz.
 */
class CameraStream private constructor(
    private val names: Map<Facing, String>,
    private val pc: PeerConnection,
    private val source: VideoSource,
    private val helper: SurfaceTextureHelper,
    private val capturer: CameraVideoCapturer,
    private val transceiver: RtpTransceiver,
    private val events: Events,
    private val upright: Upright,
    override val encoder: String,
    override val offerSdp: String,
    @Volatile private var config: CameraConfig,
) : CameraMedia {
    override val size: DisplaySize get() = config.resolution.size

    /** Kapanışla yarışan işler kapanmış kamerayı yeniden açmasın, bırakılmış nesneye dokunmasın. */
    private val lock = Any()
    private var closed = false

    private fun <T> whileOpen(block: () -> T): T = synchronized(lock) {
        if (closed) throw CameraException("camera_failed", "Kamera kapandı")
        block()
    }

    override suspend fun answer(sdp: String) {
        try {
            pc.await { o ->
                whileOpen { setRemoteDescription(o, SessionDescription(SessionDescription.Type.ANSWER, sdp)) }
            }
        } catch (e: WebRtcStream.SdpException) {
            throw IllegalArgumentException(e.message)
        }
    }

    override suspend fun configure(c: CameraConfig) = withContext(Dispatchers.IO) {
        if (c.facing != config.facing) {
            switchTo(names[c.facing] ?: throw CameraException("camera_failed", "Telefonda bu kamera yok"))
        }
        whileOpen {
            if (c.resolution != config.resolution) {
                val s = c.resolution.size
                source.adaptOutputFormat(s.width, s.height, FPS)
                capturer.changeCaptureFormat(s.width, s.height, FPS)
                limitBitrate(transceiver, c.resolution)
            }
            upright.extra = c.rotation
            config = c
        }
    }

    private suspend fun switchTo(name: String) {
        val done = CompletableDeferred<String?>()
        val handler = object : CameraVideoCapturer.CameraSwitchHandler {
            override fun onCameraSwitchDone(front: Boolean) {
                done.complete(null)
            }

            override fun onCameraSwitchError(error: String?) {
                done.complete(error ?: "?")
            }
        }
        whileOpen { capturer.switchCamera(handler, name) }
        val error = withTimeoutOrNull(OPEN_TIMEOUT_MS) { done.await() ?: "" } ?: "zaman aşımı"
        if (error.isNotEmpty()) {
            Log.w(TAG, "kamera değiştirilemedi: $error")
            throw CameraException("camera_failed", "Telefon öteki kameraya geçemedi")
        }
    }

    override fun close() {
        synchronized(lock) {
            if (closed) return
            closed = true
            events.listener = null
            release(capturer, pc, source, helper)
        }
    }

    /** Kameranın eşzamansız olayları: önce ilk kare beklenir, sonra kopma bildirilir. */
    private class Events(@Volatile var listener: CameraListener?) : CameraVideoCapturer.CameraEventsHandler {
        /** null: ilk kare geldi; dolu: hata metni. */
        val opened = CompletableDeferred<String?>()

        private fun failed(e: String) {
            if (!opened.complete(e)) listener?.onCameraLost()
        }

        override fun onCameraError(error: String?) = failed(error ?: "?")
        override fun onCameraDisconnected() = failed("disconnected")
        override fun onCameraFreezed(error: String?) = failed(error ?: "freezed")
        override fun onCameraOpening(name: String?) = Unit
        override fun onFirstFrameAvailable() {
            opened.complete(null)
        }

        override fun onCameraClosed() = Unit
    }

    /** Kareyi [extra] + kameranın bildirdiği açı kadar çevirip `rotation = 0` ile iletir. */
    private class Upright(private val next: CapturerObserver) : CapturerObserver {
        @Volatile
        var extra = 0

        override fun onCapturerStarted(success: Boolean) = next.onCapturerStarted(success)
        override fun onCapturerStopped() = next.onCapturerStopped()

        override fun onFrameCaptured(frame: VideoFrame) {
            val angle = (frame.rotation + extra) % 360
            val b = frame.buffer
            val out = if (angle != 0 && b is TextureBufferImpl) {
                val m = Matrix().apply {
                    preTranslate(0.5f, 0.5f)
                    preRotate(angle.toFloat())
                    preTranslate(-0.5f, -0.5f)
                }
                val side = angle % 180 != 0
                VideoFrame(
                    b.applyTransformMatrix(m, if (side) b.height else b.width, if (side) b.width else b.height),
                    0, frame.timestampNs,
                )
            } else {
                b.retain()
                VideoFrame(b, angle, frame.timestampNs)
            }
            next.onFrameCaptured(out)
            out.release()
        }
    }

    companion object {
        private const val TAG = "CameraStream"
        private const val FPS = 30
        private const val OPEN_TIMEOUT_MS = 6_000L

        internal suspend fun open(ctx: Context, names: Map<Facing, String>, c: CameraConfig, l: CameraListener): CameraStream {
            if (ctx.checkSelfPermission(android.Manifest.permission.CAMERA) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                throw CameraException("camera_permission", "Telefonda kamera izni yok")
            }
            val name = names[c.facing] ?: throw CameraException("camera_failed", "Telefonda bu kamera yok")
            val (f, egl) = WebRtcStream.factory(ctx)
            val gathered = CompletableDeferred<Unit>()
            val cfg = PeerConnection.RTCConfiguration(emptyList()).apply {
                sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
                tcpCandidatePolicy = PeerConnection.TcpCandidatePolicy.DISABLED
                continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_ONCE
            }
            val ice = object : StreamListener {
                override fun onIce(s: Ice) = l.onIce(s)
                override fun onInput(raw: String) = Unit
            }
            val pc = f.createPeerConnection(cfg, WebRtcStream.observer(ice, gathered)) ?: error("PeerConnection kurulamadı")
            val source = f.createVideoSource(false)
            val helper = SurfaceTextureHelper.create("rc-camera", egl.eglBaseContext)
            val events = Events(l)
            val capturer = Camera2Enumerator(ctx).createCapturer(name, events)
            try {
                val upright = Upright(source.capturerObserver).also { it.extra = c.rotation }
                capturer.initialize(helper, ctx, upright)
                val s = c.resolution.size
                source.adaptOutputFormat(s.width, s.height, FPS)
                capturer.startCapture(s.width, s.height, FPS)
                val error = withTimeoutOrNull(OPEN_TIMEOUT_MS) { events.opened.await() ?: "" } ?: "zaman aşımı"
                if (error.isNotEmpty()) throw openError(ctx, error)
                // Kimlik benzersizdir: PC, sanal kameraya vereceği izi kimliğinden bulur.
                val track = f.createVideoTrack("camera-${UUID.randomUUID()}", source)
                val tr = pc.addTransceiver(
                    track,
                    RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.SEND_ONLY, listOf("rc-camera")),
                )
                limitBitrate(tr, c.resolution)
                val offer = pc.awaitSdp { o -> createOffer(o, MediaConstraints()) }
                pc.await { o -> setLocalDescription(o, offer) }
                withTimeoutOrNull(WebRtcStream.GATHER_TIMEOUT_MS) { gathered.await() }
                val sdp = pc.localDescription?.description ?: offer.description
                return CameraStream(names, pc, source, helper, capturer, tr, events, upright, WebRtcStream.encoderName, sdp, c)
            } catch (t: Throwable) {
                events.listener = null
                release(capturer, pc, source, helper)
                throw t
            }
        }

        /** Android kameranın neden açılamadığını metinle bildirir. */
        private fun openError(ctx: Context, error: String): CameraException {
            Log.w(TAG, "kamera açılamadı: $error")
            val policy = runCatching {
                ctx.getSystemService(android.app.admin.DevicePolicyManager::class.java).getCameraDisabled(null)
            }.getOrDefault(false)
            return when {
                policy -> CameraException("camera_failed", "Kamera bu telefonda yönetici tarafından kapatılmış")
                error == "disconnected" || "in use" in error -> CameraException("camera_in_use", "Kamera başka bir uygulamada kullanılıyor")
                else -> CameraException("camera_failed", "Telefonun kamerası açılamadı")
            }
        }

        private fun limitBitrate(tr: RtpTransceiver, r: CameraResolution) {
            val sender = tr.sender
            val p = sender.parameters
            p.encodings.forEach {
                it.maxBitrateBps = r.bitrate
                it.maxFramerate = FPS
            }
            sender.parameters = p
        }

        private fun release(capturer: CameraVideoCapturer, pc: PeerConnection, source: VideoSource, helper: SurfaceTextureHelper) {
            runCatching { capturer.stopCapture() }
            runCatching { capturer.dispose() }
            runCatching { pc.close() }
            runCatching { pc.dispose() }
            runCatching { source.dispose() }
            runCatching { helper.dispose() }
        }
    }
}
