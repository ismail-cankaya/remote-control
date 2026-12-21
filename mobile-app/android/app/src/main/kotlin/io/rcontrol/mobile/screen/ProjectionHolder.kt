package io.rcontrol.mobile.screen

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import io.rcontrol.mobile.agent.AgentService
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Tek MediaProjection ve tek VirtualDisplay (ADR-0030 §4). Android 14+ bir onayla yalnız bir
 * VirtualDisplay kurulabildiği için ekran yayınlar arasında yeniden kullanılır; "açık tut"
 * modunda yüzeysiz bekler.
 */
object ProjectionHolder {
    private const val TAG = "ProjectionHolder"

    @Volatile
    var projection: MediaProjection? = null
        private set
    private var display: VirtualDisplay? = null
    private var pending: CompletableDeferred<Pair<Int, Intent?>>? = null
    private val main = Handler(Looper.getMainLooper())

    private val _revoked = MutableSharedFlow<Unit>(extraBufferCapacity = 4)

    /** Sistem ya da kullanıcı projeksiyonu durdurdu. */
    val revoked: SharedFlow<Unit> = _revoked

    fun consentIntent(ctx: Context): Intent {
        val mpm = ctx.getSystemService(MediaProjectionManager::class.java)
        return if (Build.VERSION.SDK_INT >= 34) {
            // "Tüm ekran": uygulama seçimi çıkmaz (ADR-0031 §2).
            mpm.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
        } else {
            mpm.createScreenCaptureIntent()
        }
    }

    /** [ConsentActivity] sonucu. */
    fun onConsentResult(code: Int, data: Intent?) {
        pending?.complete(code to data)
    }

    /**
     * Onay ister ve en çok [timeoutMs] bekler. [auto] ise onay penceresine erişilebilirlik
     * hizmeti 10 sn içinde basar (ADR-0031); günlüğe [viewer] (isteyen kumanda) yazılır. Verilirse projeksiyon alınır. [show], [ConsentActivity]
     * niyetini gösterir (varsayılan: doğrudan başlatır; arka plandan başlatılamıyorsa bildirim).
     * @return true: verildi; false: reddedildi; null: süre doldu.
     */
    suspend fun requestConsent(
        ctx: Context,
        auto: Boolean,
        viewer: String,
        timeoutMs: Long = 60_000,
        show: (Intent) -> Unit = { ctx.startActivity(it) },
    ): Boolean? {
        val d = CompletableDeferred<Pair<Int, Intent?>>()
        pending = d
        val until = System.currentTimeMillis() + 10_000
        if (auto) ConsentClicker.arm(until, viewer)
        show(Intent(ctx, ConsentActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION))
        val r = try {
            withTimeoutOrNull(timeoutMs) { d.await() }
        } finally {
            // Yalnız kendi isteğini temizler: arada başlayan yeni isteğin beklemesi silinmez.
            if (pending === d) pending = null
            ConsentClicker.disarm(until)
        }
        if (r == null) return null
        val (code, data) = r
        if (code != Activity.RESULT_OK || data == null) return false
        // Android 14: mediaProjection türündeki ön plan servisi getMediaProjection'dan önce.
        AgentService.setProjectionForeground(true)
        val mpm = ctx.getSystemService(MediaProjectionManager::class.java)
        val p = mpm.getMediaProjection(code, data) ?: return false
        p.registerCallback(
            object : MediaProjection.Callback() {
                override fun onStop() {
                    Log.i(TAG, "projeksiyon durdu")
                    release(stopProjection = false)
                    _revoked.tryEmit(Unit)
                }
            },
            main,
        )
        projection = p
        return true
    }

    /** Ekranı [surface]'a bağlar; VirtualDisplay ilk çağrıda kurulur, sonra yeniden boyutlanır. */
    fun attach(width: Int, height: Int, dpi: Int, surface: Surface?): Boolean {
        val p = projection ?: return false
        val d = display
        if (d == null) {
            display = p.createVirtualDisplay(
                "rc-screen", width, height, dpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, surface, null, main,
            )
        } else {
            d.resize(width, height, dpi)
            d.surface = surface
        }
        return display != null
    }

    /** Yüzeyi ayırır; projeksiyon sürer ("açık tut"). */
    fun detach() {
        display?.surface = null
    }

    fun hasProjection(): Boolean = projection != null

    /** Projeksiyonu kapatır; ön plan türü connectedDevice'a döner. */
    fun stop() = release(stopProjection = true)

    private fun release(stopProjection: Boolean) {
        display?.release()
        display = null
        val p = projection
        projection = null
        if (stopProjection) runCatching { p?.stop() }
        AgentService.setProjectionForeground(false)
    }
}
