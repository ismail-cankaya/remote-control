package io.rcontrol.mobile

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.media.ImageReader
import android.media.MediaCodecList
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.PowerManager
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.agent.RcAccessibilityService
import io.rcontrol.mobile.screen.ConsentClicker
import io.rcontrol.mobile.screen.ProjectionHolder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Faz 6 Task 1 telefon denemesi (yalnız debug derlemesi). Sonuçlar ekranda ve
 * `files/spike.log`'da; kareler `files/spike_first.png`, `files/spike_last.png`.
 */
class SpikeActivity : Activity() {
    private lateinit var log: TextView
    private lateinit var first: ImageView
    private lateinit var last: ImageView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val col = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(32, 32, 32, 32) }
        fun button(text: String, f: () -> Unit) = col.addView(Button(this).apply { this.text = text; setOnClickListener { f() } })
        button("(a) 15 sn sonra onay iste (otomatik onay açık)") { consent(auto = true) }
        button("(a2) 15 sn sonra onay iste (otomatik onay kapalı)") { consent(auto = false) }
        button("(b) Projeksiyon: 60 sn kare say, ilk/son kare PNG") { capture() }
        button("(c) 15 sn sonra ekranı uyandır") { wake() }
        button("(d) H.264 kodlayıcıları listele") { encoders() }
        button("Projeksiyonu durdur") { ProjectionHolder.stop(); write("projeksiyon durduruldu") }
        log = TextView(this).also { col.addView(it) }
        first = ImageView(this).also { col.addView(it, LinearLayout.LayoutParams(400, 800)) }
        last = ImageView(this).also { col.addView(it, LinearLayout.LayoutParams(400, 800)) }
        setContentView(ScrollView(this).apply { addView(col) })
        write("Telefon: ${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT}); " +
            "ajan çalışıyor: ${AgentService.running}; erişilebilirlik: ${RcAccessibilityService.connected}")
    }

    override fun onResume() {
        super.onResume()
        log.text = runCatching { file("spike.log").readText() }.getOrDefault("")
        showPngs()
    }

    private fun consent(auto: Boolean) {
        write("(a) auto=$auto: 15 sn içinde telefonu kilitleyin")
        scope.launch {
            delay(15_000)
            val t0 = System.currentTimeMillis()
            val r = runCatching { ProjectionHolder.requestConsent(applicationContext, auto, "deneme") }
            write("(a) auto=$auto sonuç=${r.getOrElse { "hata: $it" }} (true=verildi, false=reddedildi, null=60 sn doldu) " +
                "süre=${System.currentTimeMillis() - t0} ms; görülen pencereler: ${ConsentClicker.lastSeen}; " +
                "projeksiyon=${ProjectionHolder.hasProjection()}")
        }
    }

    private fun capture() {
        if (!ProjectionHolder.hasProjection()) {
            write("(b) önce (a) ile projeksiyon alın")
            return
        }
        val dm = resources.displayMetrics
        val w = dm.widthPixels / 2 / 2 * 2
        val h = dm.heightPixels / 2 / 2 * 2
        val th = HandlerThread("spike").apply { start() }
        val reader = ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 2)
        var frames = 0
        var savedFirst = false
        reader.setOnImageAvailableListener({ r ->
            val img = r.acquireLatestImage() ?: return@setOnImageAvailableListener
            frames++
            if (!savedFirst || frames % 30 == 0) {
                val p = img.planes[0]
                val bmp = Bitmap.createBitmap(p.rowStride / p.pixelStride, h, Bitmap.Config.ARGB_8888)
                bmp.copyPixelsFromBuffer(p.buffer)
                file(if (!savedFirst) "spike_first.png" else "spike_last.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 90, it) }
                savedFirst = true
            }
            img.close()
        }, Handler(th.looper))
        val ok = ProjectionHolder.attach(w, h, dm.densityDpi / 2, reader.surface)
        write("(b) yakalama başladı=$ok ${w}x$h; 60 sn içinde telefonu kilitleyin, sonra açın")
        scope.launch {
            delay(60_000)
            ProjectionHolder.detach()
            write("(b) 60 sn: kare=$frames, projeksiyon yaşıyor=${ProjectionHolder.hasProjection()}")
            reader.close()
            th.quitSafely()
            runOnUiThread { showPngs() }
        }
    }

    private fun wake() {
        write("(c) 15 sn içinde ekranı kapatın")
        scope.launch {
            delay(15_000)
            val pm = getSystemService(PowerManager::class.java)
            @Suppress("DEPRECATION")
            val wl = pm.newWakeLock(PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP, "rc:spike")
            wl.acquire(10_000)
            delay(500)
            write("(c) uyandırma denendi; ekran açık=${pm.isInteractive}")
        }
    }

    private fun encoders() {
        val list = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
            .filter { it.isEncoder && it.supportedTypes.any { t -> t.equals("video/avc", true) } }
            .joinToString { "${it.name}(hw=${if (Build.VERSION.SDK_INT >= 29) it.isHardwareAccelerated else "?"})" }
        write("(d) H.264 kodlayıcılar: $list")
    }

    private fun showPngs() {
        runCatching { first.setImageBitmap(android.graphics.BitmapFactory.decodeFile(file("spike_first.png").path)) }
        runCatching { last.setImageBitmap(android.graphics.BitmapFactory.decodeFile(file("spike_last.png").path)) }
    }

    private fun file(name: String) = File(filesDir, name)

    private fun write(line: String) {
        val stamp = SimpleDateFormat("HH:mm:ss", Locale.ROOT).format(Date())
        file("spike.log").appendText("$stamp $line\n")
        runOnUiThread { if (::log.isInitialized) log.text = file("spike.log").readText() }
    }

    private companion object {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    }
}
