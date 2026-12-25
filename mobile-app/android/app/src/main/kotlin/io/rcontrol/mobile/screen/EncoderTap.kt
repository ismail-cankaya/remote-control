package io.rcontrol.mobile.screen

import org.webrtc.EncodedImage
import org.webrtc.VideoCodecInfo
import org.webrtc.VideoCodecStatus
import org.webrtc.VideoEncoder
import org.webrtc.VideoEncoderFactory
import org.webrtc.VideoFrame

/**
 * Donanım kodlayıcısının ürettiği kareleri kayda da verir (ADR-0096): ekran ikinci kez kodlanmaz.
 * Yalnız Java tarafındaki kodlayıcılar sarılabilir; yazılım kodlayıcıları yerel koddadır.
 */
class EncoderTap {
    /** Kare ve anahtar kare olup olmadığı; null: kayıt yok. */
    @Volatile
    var sink: ((ByteArray, Boolean) -> Unit)? = null

    /** Sonraki kare anahtar kare olsun (akışta kendiliğinden gelmez). */
    @Volatile
    var wantKey = false

    fun wrap(base: VideoEncoderFactory) = object : VideoEncoderFactory {
        override fun createEncoder(info: VideoCodecInfo): VideoEncoder? = base.createEncoder(info)?.let(::Tapped)
        override fun getSupportedCodecs(): Array<VideoCodecInfo> = base.supportedCodecs
    }

    // `by` ile devretme Java'nın varsayılan metotlarını kapsamaz; hepsi açıkça yazılır.
    private inner class Tapped(private val e: VideoEncoder) : VideoEncoder {
        override fun createNative(webrtcEnvRef: Long) = e.createNative(webrtcEnvRef)
        override fun isHardwareEncoder() = e.isHardwareEncoder
        override fun release(): VideoCodecStatus = e.release()
        override fun setRateAllocation(a: VideoEncoder.BitrateAllocation, fps: Int): VideoCodecStatus = e.setRateAllocation(a, fps)
        override fun setRates(p: VideoEncoder.RateControlParameters): VideoCodecStatus = e.setRates(p)
        override fun getScalingSettings(): VideoEncoder.ScalingSettings = e.scalingSettings
        override fun getResolutionBitrateLimits(): Array<VideoEncoder.ResolutionBitrateLimits> = e.resolutionBitrateLimits
        override fun getImplementationName(): String = e.implementationName
        override fun getEncoderInfo(): VideoEncoder.EncoderInfo = e.encoderInfo

        override fun initEncode(s: VideoEncoder.Settings, cb: VideoEncoder.Callback): VideoCodecStatus =
            e.initEncode(s) { image, info ->
                sink?.let { out ->
                    val b = image.buffer.duplicate()
                    val bytes = ByteArray(b.remaining()).also(b::get)
                    runCatching { out(bytes, image.frameType == EncodedImage.FrameType.VideoFrameKey) }
                }
                cb.onEncodedFrame(image, info)
            }

        override fun encode(f: VideoFrame, info: VideoEncoder.EncodeInfo): VideoCodecStatus {
            if (!wantKey || sink == null) return e.encode(f, info)
            wantKey = false
            return e.encode(f, VideoEncoder.EncodeInfo(arrayOf(EncodedImage.FrameType.VideoFrameKey)))
        }
    }
}
