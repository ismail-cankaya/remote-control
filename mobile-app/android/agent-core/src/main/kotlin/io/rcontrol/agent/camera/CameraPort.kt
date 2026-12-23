package io.rcontrol.agent.camera

import io.rcontrol.agent.screen.DisplaySize
import io.rcontrol.agent.screen.Ice

/** Hangi kamera (protocol/README.md §5.16). */
enum class Facing(val wire: String) {
    FRONT("front"), BACK("back");

    companion object {
        fun parse(s: String): Facing? = entries.firstOrNull { it.wire == s }
    }
}

/** Çekim boyutu ve üst bit hızı (bit/sn); kare hızı her ikisinde 30. */
enum class CameraResolution(val wire: String, val size: DisplaySize, val bitrate: Int) {
    HD("720p", DisplaySize(1280, 720), 4_000_000),
    FULL_HD("1080p", DisplaySize(1920, 1080), 8_000_000);

    companion object {
        fun parse(s: String): CameraResolution? = entries.firstOrNull { it.wire == s }
    }
}

/** Kameranın ayarı. [rotation]: telefonun duruşuna eklenen elle döndürme (0, 90, 180, 270). */
data class CameraConfig(
    val facing: Facing = Facing.FRONT,
    val resolution: CameraResolution = CameraResolution.HD,
    val rotation: Int = 0,
) {
    init {
        require(rotation in ROTATIONS) { "rotation 0, 90, 180 ya da 270 olmalı" }
    }

    companion object {
        val ROTATIONS = setOf(0, 90, 180, 270)
    }
}

/** WebRTC ve kamera olayları; herhangi bir iş parçacığından çağrılabilir. */
interface CameraListener {
    fun onIce(s: Ice)

    /** Kamera elden gitti (başka uygulama aldı, donanım hatası, izin kaldırıldı). */
    fun onCameraLost()
}

/** Açık kamera + PeerConnection. */
interface CameraMedia {
    val offerSdp: String

    /** `h264_hw` | `vp8_sw`. */
    val encoder: String

    /** Kameranın gerçekten verdiği çekim boyutu. */
    val size: DisplaySize

    /** Bozuk SDP → [IllegalArgumentException]. */
    suspend fun answer(sdp: String)

    /** Süren yayında kamerayı, boyutu ya da döndürmeyi değiştirir; olmazsa ya da kapandıysa [CameraException]. */
    suspend fun configure(c: CameraConfig)

    /** Kamerayı kapatır; süren [configure] ya da [answer] onu yeniden açamaz. */
    fun close()
}

/** Kamera açılamadı. [reason]: `camera_in_use` | `camera_permission` | `camera_failed`. */
class CameraException(val reason: String, message: String) : Exception(message)

/** Android'e özgü kamera parçası (ADR-0061); `app` modülü uygular, testlerde sahte. */
interface CameraPort {
    /** Telefondaki kameralar; boşsa özellik desteklenmez. */
    fun facings(): Set<Facing>

    /** Kamerayı açıp yayını kurar; olmazsa [CameraException]. İptal edilirse açtığını kapatır. */
    suspend fun open(c: CameraConfig, l: CameraListener): CameraMedia
}
