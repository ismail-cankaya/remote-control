package io.rcontrol.mobile.screen

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Point
import android.hardware.display.DisplayManager
import android.view.Display
import io.rcontrol.agent.screen.EditOp
import io.rcontrol.agent.screen.Gesture
import io.rcontrol.agent.screen.GestureSink
import io.rcontrol.agent.screen.Px
import io.rcontrol.mobile.agent.RcAccessibilityService
import kotlin.math.max

/**
 * PC'den gelen hareketleri erişilebilirlik hizmetiyle uygular (ADR-0030 §7). Hizmet bağlı
 * değilse her hareket `false` döner (yayın sürer, yalnız kontrol yoktur).
 */
object GestureExecutor : GestureSink {
    private const val TAP_MS = 50L
    private const val SCROLL_MS = 100L
    private const val END_MS = 16L

    private var stroke: GestureDescription.StrokeDescription? = null
    private var last = Px(0f, 0f)

    @Synchronized
    override fun perform(g: Gesture): Boolean {
        val s = RcAccessibilityService.service ?: return false.also { stroke = null }
        return when (g) {
            is Gesture.Tap -> dispatch(s, stroke(path(g.at), TAP_MS, false))
            is Gesture.LongPress -> dispatch(s, stroke(path(g.at), g.ms, false))
            is Gesture.StrokeStart -> {
                val from = clamp(s, g.from)
                val to = clamp(s, g.to)
                val d = stroke(line(from, to), g.ms, true)
                stroke = d
                last = to
                dispatch(s, d)
            }
            is Gesture.StrokeMove -> continueStroke(s, g.to, g.ms, true)
            is Gesture.StrokeEnd -> continueStroke(s, g.at, END_MS, false).also { stroke = null }
            is Gesture.Scroll -> {
                val from = clamp(s, g.at)
                dispatch(s, stroke(line(from, clamp(s, Px(from.x, from.y + g.dyPx))), SCROLL_MS, false))
            }
            is Gesture.Global -> RcAccessibilityService.perform(g.action)
            is Gesture.Text -> TextEditor.apply(s, EditOp.Insert(g.s))
            is Gesture.EditKey -> TextEditor.apply(s, EditOp.Key(g.key))
        }
    }

    private fun continueStroke(s: AccessibilityService, to: Px, ms: Long, willContinue: Boolean): Boolean {
        val prev = stroke ?: return false
        val p = clamp(s, to)
        val d = prev.continueStroke(line(last, p), 0, max(1, ms), willContinue)
        stroke = if (willContinue) d else null
        last = p
        return dispatch(s, d)
    }

    private fun stroke(p: Path, ms: Long, willContinue: Boolean) =
        GestureDescription.StrokeDescription(p, 0, max(1, ms), willContinue)

    private fun dispatch(s: AccessibilityService, d: GestureDescription.StrokeDescription): Boolean =
        s.dispatchGesture(GestureDescription.Builder().addStroke(d).build(), null, null)

    private fun path(at: Px) = Path().apply { moveTo(at.x.coerceAtLeast(0f), at.y.coerceAtLeast(0f)) }

    private fun line(a: Px, b: Px) = Path().apply {
        moveTo(a.x, a.y)
        lineTo(b.x, b.y)
    }

    /** Ekran içinde tutar (hareket koordinatları negatif ya da sınır dışı olamaz). */
    private fun clamp(s: AccessibilityService, p: Px): Px {
        val size = Point()
        @Suppress("DEPRECATION")
        s.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY).getRealSize(size)
        return Px(p.x.coerceIn(0f, (size.x - 1).toFloat()), p.y.coerceIn(0f, (size.y - 1).toFloat()))
    }
}
