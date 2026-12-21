package io.rcontrol.mobile.screen

import android.accessibilityservice.AccessibilityService
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import io.rcontrol.agent.screen.shouldClick

/**
 * Ekran kaydı onay penceresine otomatik basma (ADR-0031). Yalnız [arm] ile açılan dar pencerede
 * ve yalnız izinli paketlerin penceresinde çalışır; başka hiçbir düğmeye basmaz.
 */
object ConsentClicker {
    private const val TAG = "ConsentClicker"

    /** Onay penceresini gösteren paket (ADR-0031: yalnız sistem arayüzü; Task 1 denemesiyle doğrulanır). */
    val allowedPackages = setOf("com.android.systemui")
    private val buttonIds = listOf("android:id/button1")
    private val buttonTexts = listOf("Şimdi başlat", "Başlat", "Start now", "Start")

    @Volatile
    private var armedUntil = 0L

    @Volatile
    private var viewer = ""

    /** Deneme günlüğü: kurulu pencerede görülen paket/sınıf ve sonuç. */
    @Volatile
    var lastSeen: String = ""
        private set

    /** [viewer]: onayı isteyen kumanda (günlük). */
    fun arm(untilMs: Long, viewer: String) {
        this.viewer = viewer
        armedUntil = untilMs
        lastSeen = ""
    }

    fun disarm() {
        armedUntil = 0
    }

    /** Yalnız [untilMs] ile kurulmuşsa kapatır (eski isteğin bitişi yenisini kapatmasın). */
    fun disarm(untilMs: Long) {
        if (armedUntil == untilMs) armedUntil = 0
    }

    fun armed(now: Long = System.currentTimeMillis()) = now < armedUntil

    fun onEvent(s: AccessibilityService, e: AccessibilityEvent) {
        if (e.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || !armed()) return
        val pkg = e.packageName?.toString().orEmpty()
        lastSeen += "$pkg/${e.className};"
        if (!shouldClick(pkg, System.currentTimeMillis(), armedUntil, allowedPackages)) return
        // Olayın paketi değil, aranan pencerenin kendisi sistem arayüzü olmalı (ön plandaki bir
        // uygulamanın iletişim kutusuna basılmasın).
        val root = s.rootInActiveWindow ?: return
        if (root.packageName?.toString() !in allowedPackages) return
        val btn = find(root) ?: return
        if (btn.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
            disarm()
            val at = java.time.Instant.now()
            lastSeen += "tıklandı:${btn.text}@$at;"
            Log.i(TAG, "ekran kaydı onayı otomatik verildi: kumanda=$viewer zaman=$at paket=$pkg")
        }
    }

    private fun find(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        for (id in buttonIds) root.findAccessibilityNodeInfosByViewId(id).firstOrNull { it.isClickable }?.let { return it }
        for (t in buttonTexts) {
            root.findAccessibilityNodeInfosByText(t).firstOrNull { it.isClickable && it.text?.toString().equals(t, ignoreCase = true) }
                ?.let { return it }
        }
        return null
    }
}
