package io.rcontrol.agent.testagent

import io.rcontrol.agent.camera.CameraConfig
import io.rcontrol.agent.camera.CameraListener
import io.rcontrol.agent.camera.CameraMedia
import io.rcontrol.agent.camera.CameraPort
import io.rcontrol.agent.camera.Facing

/** JVM test ajanının sahte kamerası (`--camera-fake`): görüntü yoktur, yalnız protokol akışı sınanır. */
class FakeCameraPort : CameraPort {
    override fun facings() = Facing.entries.toSet()

    override suspend fun open(c: CameraConfig, l: CameraListener): CameraMedia = object : CameraMedia {
        override val offerSdp = "v=0\r\ns=kamera\r\n"
        override val encoder = "h264_hw"

        @Volatile
        override var size = c.resolution.size
        override suspend fun answer(sdp: String) = Unit
        override suspend fun configure(c: CameraConfig) {
            size = c.resolution.size
        }
        override fun close() = Unit
    }
}
