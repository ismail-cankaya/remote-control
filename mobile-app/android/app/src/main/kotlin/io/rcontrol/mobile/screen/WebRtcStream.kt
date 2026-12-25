package io.rcontrol.mobile.screen

import android.content.Context
import android.os.SystemClock
import android.util.Log
import io.rcontrol.agent.screen.DisplaySize
import io.rcontrol.agent.screen.Ice
import io.rcontrol.agent.screen.MediaSession
import io.rcontrol.agent.screen.Quality
import io.rcontrol.agent.screen.RecordFrames
import io.rcontrol.agent.screen.RecordSink
import io.rcontrol.agent.screen.StreamListener
import io.rcontrol.agent.screen.bitrate
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import org.webrtc.DataChannel
import org.webrtc.EglBase
import org.webrtc.HardwareVideoEncoderFactory
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RtpTransceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.SoftwareVideoEncoderFactory
import org.webrtc.SurfaceTextureHelper
import org.webrtc.VideoCodecInfo
import org.webrtc.VideoEncoder
import org.webrtc.VideoEncoderFactory
import org.webrtc.VideoSource
import java.nio.ByteBuffer
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Telefon ekranının WebRTC yayını (ADR-0030 §3–4): tek video izi (yalnız gönderim) ve `input`
 * DataChannel'ı. Kodlayıcı donanım H.264'tür; cihazda yoksa yazılım VP8. ICE sunucusu yoktur
 * (yerel ağ), adaylar yalnız UDP; teklif adaylar toplanınca ya da 2 sn sonra döner.
 */
class WebRtcStream private constructor(
    private val pc: PeerConnection,
    private val source: VideoSource,
    private val helper: SurfaceTextureHelper,
    private val capturer: RcScreenCapturer,
    private val transceiver: RtpTransceiver,
    private val channel: DataChannel,
    private val tap: EncoderTap?,
    override val encoder: String,
    override val offerSdp: String,
    @Volatile override var size: DisplaySize,
) : MediaSession {
    override suspend fun answer(sdp: String) {
        try {
            pc.await { o -> setRemoteDescription(o, SessionDescription(SessionDescription.Type.ANSWER, sdp)) }
        } catch (e: SdpException) {
            throw IllegalArgumentException(e.message)
        }
    }

    override fun setQuality(q: Quality, size: DisplaySize): DisplaySize {
        capturer.changeCaptureFormat(size.width, size.height, FPS)
        applyBitrate(transceiver, q)
        this.size = size
        return size
    }

    private var recording: Recording? = null
    private val finished = mutableListOf<DataChannel>()

    /** SCTP kurulu olduğundan `record` kanalı yeniden anlaşma gerektirmez. */
    @Synchronized
    override fun record(on: Boolean): String? {
        val tap = tap ?: return "unsupported"
        recording?.let {
            if (on) return null
            it.stop(tap)
            finished += it.channel
            recording = null
        }
        if (!on) return null
        val dc = pc.createDataChannel("record", DataChannel.Init().apply { ordered = true }) ?: return "unsupported"
        recording = Recording(dc, tap) { runCatching { helper.forceFrame() } }
        return null
    }

    /** Ekran değişmese de ilk kare gitsin diye kanal açılınca son kare yeniden kodlatılır. */
    private class Recording(val channel: DataChannel, tap: EncoderTap, forceFrame: () -> Unit) {
        private val frames = RecordFrames(
            object : RecordSink {
                override val open get() = channel.state() == DataChannel.State.OPEN
                override fun buffered() = channel.bufferedAmount()
                override fun send(b: ByteArray) = channel.send(DataChannel.Buffer(ByteBuffer.wrap(b), true))
            },
            SystemClock::elapsedRealtime,
        ) { tap.wantKey = true }

        init {
            channel.registerObserver(object : DataChannel.Observer {
                override fun onBufferedAmountChange(previous: Long) = Unit
                override fun onMessage(b: DataChannel.Buffer) = Unit
                override fun onStateChange() {
                    if (channel.state() != DataChannel.State.OPEN) return
                    tap.wantKey = true
                    forceFrame()
                }
            })
            tap.sink = frames::frame
        }

        fun stop(tap: EncoderTap) {
            tap.sink = null
            frames.stop()
            runCatching { channel.unregisterObserver() }
            runCatching { channel.close() }
        }
    }

    override fun close() {
        synchronized(this) {
            record(false)
            finished.forEach { runCatching { it.dispose() } }
            finished.clear()
        }
        runCatching { capturer.stopCapture() }
        runCatching { capturer.dispose() }
        runCatching { channel.unregisterObserver() }
        // DataChannel'ın yerel nesnesi PeerConnection.dispose ile silinmez: ayrıca kapatılır.
        runCatching { channel.close() }
        runCatching { channel.dispose() }
        runCatching { pc.close() }
        runCatching { pc.dispose() }
        runCatching { source.dispose() }
        runCatching { helper.dispose() }
    }

    internal class SdpException(message: String) : Exception(message)

    companion object {
        private const val TAG = "WebRtcStream"
        const val FPS = 30
        internal const val GATHER_TIMEOUT_MS = 2_000L

        private var factory: PeerConnectionFactory? = null
        private var screenFactory: PeerConnectionFactory? = null
        private var screenTap: EncoderTap? = null
        private var egl: EglBase? = null
        internal var encoderName = ""
            private set

        /** Fabrika süreç başına bir kez; flutter_webrtc ile aynı libwebrtc kopyası (ADR-0030 §3). */
        @Synchronized
        internal fun factory(ctx: Context): Pair<PeerConnectionFactory, EglBase> {
            factory?.let { return it to egl!! }
            HotspotNetworkDetector.install()
            PeerConnectionFactory.initialize(
                PeerConnectionFactory.InitializationOptions.builder(ctx.applicationContext).createInitializationOptions(),
            )
            val e = EglBase.create()
            val (enc, name) = chooseEncoder(e)
            val f = PeerConnectionFactory.builder().setVideoEncoderFactory(enc).createPeerConnectionFactory()
            Log.i(TAG, "kodlayıcı: $name")
            factory = f
            egl = e
            encoderName = name
            return f to e
        }

        /**
         * Ekranın kendi fabrikası: kodlayıcısı [EncoderTap] ile sarılır, böylece aynı anda süren
         * kamera yayınının kareleri ekran kaydına karışmaz. Donanım H.264 yoksa kayıt da yoktur.
         */
        @Synchronized
        private fun screenFactory(ctx: Context): Triple<PeerConnectionFactory, EglBase, EncoderTap?> {
            val (_, e) = factory(ctx)
            screenFactory?.let { return Triple(it, e, screenTap) }
            val (enc, name) = chooseEncoder(e)
            val tap = if (name == "h264_hw") EncoderTap() else null
            val f = PeerConnectionFactory.builder()
                .setVideoEncoderFactory(if (tap == null) enc else tap.wrap(enc))
                .createPeerConnectionFactory()
            screenFactory = f
            screenTap = tap
            return Triple(f, e, tap)
        }

        /** Donanım H.264 (Constrained Baseline) varsa o, yoksa yazılım VP8; teklifte tek kodlayıcı ailesi. */
        private fun chooseEncoder(e: EglBase): Pair<VideoEncoderFactory, String> {
            val hw = HardwareVideoEncoderFactory(e.eglBaseContext, false, false)
            val h264 = hw.supportedCodecs.filter { it.name.equals("H264", ignoreCase = true) }
            if (h264.isNotEmpty()) return only(hw, h264) to "h264_hw"
            val sw = SoftwareVideoEncoderFactory()
            return only(sw, sw.supportedCodecs.filter { it.name.equals("VP8", ignoreCase = true) }) to "vp8_sw"
        }

        private fun only(base: VideoEncoderFactory, codecs: List<VideoCodecInfo>) = object : VideoEncoderFactory {
            override fun createEncoder(info: VideoCodecInfo): VideoEncoder? = base.createEncoder(info)
            override fun getSupportedCodecs(): Array<VideoCodecInfo> = codecs.toTypedArray()
        }

        /** Yakalamayı başlatır ve teklifi hazırlar. */
        suspend fun open(ctx: Context, q: Quality, size: DisplaySize, dpi: Int, l: StreamListener): WebRtcStream {
            val (f, e, tap) = screenFactory(ctx)
            val gathered = CompletableDeferred<Unit>()
            val cfg = PeerConnection.RTCConfiguration(emptyList()).apply {
                sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
                tcpCandidatePolicy = PeerConnection.TcpCandidatePolicy.DISABLED
                continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_ONCE
            }
            val pc = f.createPeerConnection(cfg, observer(l, gathered)) ?: error("PeerConnection kurulamadı")
            val source = f.createVideoSource(true)
            val helper = SurfaceTextureHelper.create("rc-capture", e.eglBaseContext)
            val capturer = RcScreenCapturer(dpi)
            var dc: DataChannel? = null
            try {
                capturer.initialize(helper, ctx, source.capturerObserver)
                capturer.startCapture(size.width, size.height, FPS)
                val track = f.createVideoTrack("screen", source)
                val tr = pc.addTransceiver(
                    track,
                    RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.SEND_ONLY, listOf("rc")),
                )
                applyBitrate(tr, q)
                val ch = pc.createDataChannel("input", DataChannel.Init().apply { ordered = true })
                dc = ch
                ch.registerObserver(object : DataChannel.Observer {
                    override fun onBufferedAmountChange(previous: Long) = Unit
                    override fun onStateChange() = Unit
                    override fun onMessage(b: DataChannel.Buffer) {
                        if (b.binary) return
                        val bytes = ByteArray(b.data.remaining())
                        b.data.get(bytes)
                        l.onInput(String(bytes, Charsets.UTF_8))
                    }
                })
                val offer = pc.awaitSdp { o -> createOffer(o, MediaConstraints()) }
                pc.await { o -> setLocalDescription(o, offer) }
                withTimeoutOrNull(GATHER_TIMEOUT_MS) { gathered.await() }
                val sdp = pc.localDescription?.description ?: offer.description
                return WebRtcStream(pc, source, helper, capturer, tr, ch, tap, encoderName, sdp, size)
            } catch (t: Throwable) {
                runCatching { capturer.stopCapture() }
                runCatching { capturer.dispose() }
                dc?.let { c ->
                    runCatching { c.unregisterObserver() }
                    runCatching { c.close() }
                    runCatching { c.dispose() }
                }
                runCatching { pc.close() }
                runCatching { pc.dispose() }
                runCatching { source.dispose() }
                runCatching { helper.dispose() }
                throw t
            }
        }

        private fun applyBitrate(tr: RtpTransceiver, q: Quality) {
            val sender = tr.sender
            val p = sender.parameters
            p.encodings.forEach {
                it.maxBitrateBps = bitrate(q)
                it.maxFramerate = FPS
            }
            sender.parameters = p
        }

        internal fun observer(l: StreamListener, gathered: CompletableDeferred<Unit>) = object : PeerConnection.Observer {
            override fun onIceConnectionChange(s: PeerConnection.IceConnectionState) {
                when (s) {
                    PeerConnection.IceConnectionState.CONNECTED, PeerConnection.IceConnectionState.COMPLETED -> l.onIce(Ice.CONNECTED)
                    PeerConnection.IceConnectionState.DISCONNECTED -> l.onIce(Ice.DISCONNECTED)
                    PeerConnection.IceConnectionState.FAILED -> l.onIce(Ice.FAILED)
                    PeerConnection.IceConnectionState.CLOSED -> l.onIce(Ice.CLOSED)
                    else -> Unit
                }
            }

            override fun onIceGatheringChange(s: PeerConnection.IceGatheringState) {
                if (s == PeerConnection.IceGatheringState.COMPLETE) gathered.complete(Unit)
            }

            override fun onSignalingChange(s: PeerConnection.SignalingState) = Unit
            override fun onIceConnectionReceivingChange(receiving: Boolean) = Unit
            override fun onIceCandidate(c: IceCandidate) = Unit
            override fun onIceCandidatesRemoved(c: Array<out IceCandidate>) = Unit
            override fun onAddStream(s: MediaStream) = Unit
            override fun onRemoveStream(s: MediaStream) = Unit
            override fun onDataChannel(dc: DataChannel) = Unit
            override fun onRenegotiationNeeded() = Unit
        }

        internal suspend fun PeerConnection.awaitSdp(call: PeerConnection.(SdpObserver) -> Unit): SessionDescription =
            suspendCancellableCoroutine { cont ->
                call(object : SdpObserver {
                    override fun onCreateSuccess(d: SessionDescription) = cont.resume(d)
                    override fun onSetSuccess() = Unit
                    override fun onCreateFailure(err: String?) = cont.resumeWithException(SdpException(err ?: "teklif kurulamadı"))
                    override fun onSetFailure(err: String?) = Unit
                })
            }

        internal suspend fun PeerConnection.await(call: PeerConnection.(SdpObserver) -> Unit): Unit =
            suspendCancellableCoroutine { cont ->
                call(object : SdpObserver {
                    override fun onCreateSuccess(d: SessionDescription) = Unit
                    override fun onSetSuccess() = cont.resume(Unit)
                    override fun onCreateFailure(err: String?) = Unit
                    override fun onSetFailure(err: String?) = cont.resumeWithException(SdpException(err ?: "SDP uygulanamadı"))
                })
            }
    }
}
