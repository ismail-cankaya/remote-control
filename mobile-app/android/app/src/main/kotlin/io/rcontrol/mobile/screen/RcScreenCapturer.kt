package io.rcontrol.mobile.screen

import android.content.Context
import android.view.Surface
import org.webrtc.CapturerObserver
import org.webrtc.SurfaceTextureHelper
import org.webrtc.VideoCapturer

/**
 * [ProjectionHolder]'ın tek VirtualDisplay'ini WebRTC'nin yüzeyine bağlayan yakalayıcı
 * (ADR-0030 §4). `ScreenCapturerAndroid` her yayında yeni VirtualDisplay kurar; Android 14+
 * tek onayla buna izin vermediği için kendi yakalayıcımız. [stopCapture] yalnız yüzeyi ayırır,
 * projeksiyonu kapatmaz ("açık tut").
 */
class RcScreenCapturer(private val dpi: Int) : VideoCapturer {
    private var helper: SurfaceTextureHelper? = null
    private var observer: CapturerObserver? = null
    private var surface: Surface? = null

    override fun initialize(helper: SurfaceTextureHelper, ctx: Context, observer: CapturerObserver) {
        this.helper = helper
        this.observer = observer
    }

    override fun startCapture(width: Int, height: Int, fps: Int) {
        val h = helper ?: error("initialize çağrılmadı")
        val o = observer!!
        h.setTextureSize(width, height)
        val s = Surface(h.surfaceTexture)
        surface = s
        val ok = ProjectionHolder.attach(width, height, dpi, s)
        o.onCapturerStarted(ok)
        if (ok) h.startListening(o::onFrameCaptured)
    }

    override fun changeCaptureFormat(width: Int, height: Int, fps: Int) {
        val h = helper ?: return
        h.handler.post {
            h.setTextureSize(width, height)
            ProjectionHolder.attach(width, height, dpi, surface)
        }
    }

    override fun stopCapture() {
        helper?.stopListening()
        ProjectionHolder.detach()
        surface?.release()
        surface = null
        observer?.onCapturerStopped()
    }

    override fun dispose() {
        helper = null
        observer = null
    }

    override fun isScreencast() = true
}
