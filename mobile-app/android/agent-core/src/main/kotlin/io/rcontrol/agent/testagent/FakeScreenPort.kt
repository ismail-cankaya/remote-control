package io.rcontrol.agent.testagent

import io.rcontrol.agent.screen.Consent
import io.rcontrol.agent.screen.DisplaySize
import io.rcontrol.agent.screen.MediaSession
import io.rcontrol.agent.screen.Quality
import io.rcontrol.agent.screen.ScreenPort
import io.rcontrol.agent.screen.StreamListener
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

/**
 * JVM test ajanının sahte telefon ekranı (`--screen-fake`): onay 200 ms'de verilir, teklif sabit
 * bir H.264 SDP'sidir, her cevap kabul edilir; görüntü ve ICE yoktur. Yalnız protokol akışını
 * (start → consentPending → answer → stop) sınamak içindir.
 */
class FakeScreenPort : ScreenPort {
    @Volatile
    private var projection = false

    override fun displaySize() = DisplaySize(1080, 2400)
    override val displayChanges: Flow<DisplaySize> = emptyFlow()
    override val projectionRevoked: Flow<Unit> = emptyFlow()
    override fun hasProjection() = projection

    override suspend fun requestConsent(auto: Boolean, viewer: String): Consent {
        delay(200)
        projection = true
        return Consent.GRANTED
    }

    override suspend fun open(q: Quality, size: DisplaySize, viewer: String, l: StreamListener): MediaSession =
        object : MediaSession {
            override val offerSdp = OFFER
            override val encoder = "h264_hw"
            override var size = size
            override suspend fun answer(sdp: String) = Unit
            override fun setQuality(q: Quality, size: DisplaySize): DisplaySize = size.also { this.size = it }
            override fun record(on: Boolean): String? = null
            override fun close() = Unit
        }

    override fun stopProjection() {
        projection = false
    }

    override fun setAwake(on: Boolean) = Unit

    private companion object {
        val OFFER = listOf(
            "v=0",
            "o=- 1 2 IN IP4 127.0.0.1",
            "s=-",
            "t=0 0",
            "a=group:BUNDLE 0 1",
            "m=video 9 UDP/TLS/RTP/SAVPF 96",
            "c=IN IP4 0.0.0.0",
            "a=mid:0",
            "a=sendonly",
            "a=rtpmap:96 H264/90000",
            "a=fmtp:96 level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f",
            "m=application 9 UDP/DTLS/SCTP webrtc-datachannel",
            "c=IN IP4 0.0.0.0",
            "a=mid:1",
            "a=sctp-port:5000",
        ).joinToString("\r\n", postfix = "\r\n")
    }
}
