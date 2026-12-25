package io.rcontrol.agent.screen

import kotlinx.coroutines.flow.Flow
import kotlin.math.max
import kotlin.math.roundToInt

/** Yayın kalitesi (protocol/README.md §5.10). */
enum class Quality(val wire: String) {
    LOW("low"), MEDIUM("medium"), HIGH("high");

    companion object {
        fun parse(s: String): Quality? = entries.firstOrNull { it.wire == s }
    }
}

/** Kaliteye göre yayın boyutu: uzun kenar 1280 / 1920 / doğal; büyütme yok, çift sayı. */
fun targetSize(display: DisplaySize, q: Quality): DisplaySize {
    val long = max(display.width, display.height)
    val limit = when (q) {
        Quality.LOW -> 1280
        Quality.MEDIUM -> 1920
        Quality.HIGH -> long
    }
    if (long <= limit) return DisplaySize(even(display.width), even(display.height))
    val k = limit.toDouble() / long
    return DisplaySize(even((display.width * k).roundToInt()), even((display.height * k).roundToInt()))
}

private fun even(v: Int) = max(2, v - v % 2)

/** Bit hızı (bit/sn), PC ile aynı: 2 / 4 / 8 Mbit/sn. */
fun bitrate(q: Quality): Int = when (q) {
    Quality.LOW -> 2_000_000
    Quality.MEDIUM -> 4_000_000
    Quality.HIGH -> 8_000_000
}

enum class Consent { GRANTED, DENIED, TIMEOUT }

enum class Ice { CONNECTED, DISCONNECTED, FAILED, CLOSED }

/** WebRTC olayları; herhangi bir iş parçacığından çağrılabilir. */
interface StreamListener {
    fun onIce(s: Ice)

    /** `input` DataChannel'ından ham metin mesajı. */
    fun onInput(raw: String)
}

/** Kurulmuş bir yayın: yakalama + PeerConnection. */
interface MediaSession {
    val offerSdp: String

    /** `h264_hw` | `vp8_sw`. */
    val encoder: String
    val size: DisplaySize

    /** Bozuk SDP → [IllegalArgumentException]. */
    suspend fun answer(sdp: String)

    /** Yakalama boyutunu ve bit hızını değiştirir; uygulanan boyutu döner. */
    fun setQuality(q: Quality, size: DisplaySize): DisplaySize

    /**
     * Kareleri ayrıca `record` DataChannel'ına yazar ya da bırakır (ADR-0096). Açmadan önce
     * telefonda "kaydediliyor" görünür; `null`: oldu, yoksa neden (`unsupported`, `no_indicator`).
     */
    fun record(on: Boolean): String?
    fun close()
}

/** Android'e özgü ekran yayını parçaları (ADR-0030 §5); `app` modülü uygular, testlerde sahte. */
interface ScreenPort {
    fun displaySize(): DisplaySize
    val displayChanges: Flow<DisplaySize>

    /** Projeksiyon telefonda ya da sistemce durduruldu. */
    val projectionRevoked: Flow<Unit>
    fun hasProjection(): Boolean

    /**
     * Telefonda ekran kaydı onayı ister (en çok 60 sn); verilirse projeksiyon alınır.
     * [viewer]: isteyen kumandanın adı (otomatik onay günlüğü).
     */
    suspend fun requestConsent(auto: Boolean, viewer: String): Consent

    /** [viewer]: bildirimde gösterilen kumanda adı. */
    suspend fun open(q: Quality, size: DisplaySize, viewer: String, l: StreamListener): MediaSession
    fun stopProjection()

    /** Ekranı uyandırır ve açık tutar / bırakır. */
    fun setAwake(on: Boolean)
}

/** Hareketi uygular; erişilebilirlik hizmeti bağlı değilse false. */
fun interface GestureSink {
    fun perform(g: Gesture): Boolean
}

/** Telefondaki ekran paylaşımı ayarları (ADR-0013, ADR-0031); ikisi de varsayılan kapalı. */
interface ScreenSettings {
    fun keepSharing(): Boolean

    /** Otomatik onay gerçekten verilebilir mi (ayar açık ve uygulanabilir: erişilebilirlik bağlı). */
    fun autoConsent(): Boolean

    companion object {
        val OFF = object : ScreenSettings {
            override fun keepSharing() = false
            override fun autoConsent() = false
        }
    }
}
