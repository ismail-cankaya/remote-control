package io.rcontrol.agent.screen

import io.rcontrol.agent.device.GlobalAction
import kotlin.math.hypot
import kotlin.math.min

/** Telefon ekranının o anki yöndeki piksel boyutu. */
data class DisplaySize(val width: Int, val height: Int)

/** Ekran pikseli. */
data class Px(val x: Float, val y: Float)

/** Erişilebilirlik hizmetinin uygulayacağı hareket ([GestureSink]). */
sealed interface Gesture {
    data class Tap(val at: Px) : Gesture
    data class LongPress(val at: Px, val ms: Long) : Gesture

    /** Canlı vuruşun başı: basma anından bugüne [ms] sürede [from] → [to]; devam edecek. */
    data class StrokeStart(val from: Px, val to: Px, val ms: Long) : Gesture
    data class StrokeMove(val to: Px, val ms: Long) : Gesture
    data class StrokeEnd(val at: Px) : Gesture

    /** [dyPx] pozitif: parmak aşağı (içerik yukarıdan gelir). */
    data class Scroll(val at: Px, val dyPx: Float) : Gesture
    data class Global(val action: GlobalAction) : Gesture
    data class Text(val s: String) : Gesture
    data class EditKey(val key: Edit) : Gesture
}

enum class Edit { BACKSPACE, DELETE, ENTER, LEFT, RIGHT, HOME, END }

/**
 * PC giriş olaylarını Android hareketlerine çevirir (ADR-0030 §7). Durumludur; tek yayın içinde
 * tek iş parçacığından çağrılır.
 */
class GestureMapper(private val size: () -> DisplaySize, private val now: () -> Long) {
    private var x = 0.5
    private var y = 0.5
    private var downAt = -1L
    private var downPx = Px(0f, 0f)
    private var stroking = false
    private var lastSegAt = 0L

    fun on(m: InputMsg): List<Gesture> = when (m) {
        is InputMsg.Move -> {
            x = m.x
            y = m.y
            moved()
        }
        is InputMsg.Button -> button(m)
        is InputMsg.Wheel -> {
            if (m.dy == 0) {
                emptyList()
            } else {
                listOf(Gesture.Scroll(px(), m.dy / 120f * SCROLL_PER_NOTCH * size().height))
            }
        }
        is InputMsg.Key -> if (!m.down) emptyList() else key(m.code)
        is InputMsg.Text -> if (m.s.isEmpty()) emptyList() else listOf(Gesture.Text(m.s))
        InputMsg.ReleaseAll -> cancel()
    }

    /** Süren vuruşu bitirir (döndürme, yayın sonu); basılı durumu sıfırlar. */
    fun cancel(): List<Gesture> {
        val out = if (stroking) listOf(Gesture.StrokeEnd(px())) else emptyList()
        reset()
        return out
    }

    private fun moved(): List<Gesture> {
        if (downAt < 0) return emptyList()
        val p = px()
        val t = now()
        if (!stroking) {
            val s = size()
            if (hypot(p.x - downPx.x, p.y - downPx.y) < SLOP * min(s.width, s.height)) return emptyList()
            stroking = true
            lastSegAt = t
            // Android tek vuruşu 60 sn ile sınırlar (addStroke hata verir): süreler kısıtlanır.
            return listOf(Gesture.StrokeStart(downPx, p, min(t - downAt, MAX_LONG_PRESS_MS)))
        }
        if (t - lastSegAt < MIN_SEGMENT_MS) return emptyList()
        val ms = min(t - lastSegAt, MAX_SEGMENT_MS)
        lastSegAt = t
        return listOf(Gesture.StrokeMove(p, ms))
    }

    private fun button(m: InputMsg.Button): List<Gesture> = when (m.b) {
        "left" -> if (m.down) {
            if (downAt < 0) {
                downAt = now()
                downPx = px()
                stroking = false
            }
            emptyList()
        } else {
            leftUp()
        }
        "right" -> if (m.down) listOf(Gesture.Global(GlobalAction.BACK)) else emptyList()
        "middle" -> if (m.down) listOf(Gesture.Global(GlobalAction.HOME)) else emptyList()
        else -> emptyList()
    }

    private fun leftUp(): List<Gesture> {
        if (downAt < 0) return emptyList()
        val out = if (stroking) {
            Gesture.StrokeEnd(px())
        } else {
            val held = now() - downAt
            if (held < LONG_PRESS_MS) Gesture.Tap(downPx) else Gesture.LongPress(downPx, min(held, MAX_LONG_PRESS_MS))
        }
        reset()
        return listOf(out)
    }

    private fun key(code: String): List<Gesture> = when (code) {
        "Escape" -> listOf(Gesture.Global(GlobalAction.BACK))
        else -> EDIT_KEYS[code]?.let { listOf(Gesture.EditKey(it)) } ?: emptyList()
    }

    private fun reset() {
        downAt = -1
        stroking = false
    }

    private fun px(): Px {
        val s = size()
        return Px((x * s.width).toFloat(), (y * s.height).toFloat())
    }

    companion object {
        const val LONG_PRESS_MS = 500L
        const val MAX_LONG_PRESS_MS = 3_000L
        const val MIN_SEGMENT_MS = 30L
        const val MAX_SEGMENT_MS = 1_000L

        /** Kayma eşiği: kısa kenarın oranı. */
        const val SLOP = 0.02f

        /** Bir tekerlek çentiği (120): ekran yüksekliğinin oranı. */
        const val SCROLL_PER_NOTCH = 0.10f

        val EDIT_KEYS = mapOf(
            "Backspace" to Edit.BACKSPACE, "Delete" to Edit.DELETE, "Enter" to Edit.ENTER, "NumpadEnter" to Edit.ENTER,
            "ArrowLeft" to Edit.LEFT, "ArrowRight" to Edit.RIGHT, "Home" to Edit.HOME, "End" to Edit.END,
        )
    }
}
