package io.rcontrol.agent.screen

import io.rcontrol.agent.device.GlobalAction
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

/** PC giriş olayları → Android hareketleri (ADR-0030 §7, protocol/README.md §10 "Android'de"). */
class GestureMapperTest {
    private var t = 1_000L
    private val m = GestureMapper({ DisplaySize(1080, 2400) }, { t })

    private fun on(vararg msgs: InputMsg): List<Gesture> = msgs.flatMap { m.on(it) }
    private val down = InputMsg.Button("left", true)
    private val up = InputMsg.Button("left", false)

    @Test
    fun tapUnder500ms() {
        on(InputMsg.Move(0.5, 0.5), down)
        t += 100
        assertEquals(listOf(Gesture.Tap(Px(540f, 1200f))), on(up))
    }

    @Test
    fun longPressAt500ms() {
        on(InputMsg.Move(0.5, 0.5), down)
        t += 700
        assertEquals(listOf(Gesture.LongPress(Px(540f, 1200f), 700)), on(up))
        on(down)
        t += 5_000
        assertEquals(listOf(Gesture.LongPress(Px(540f, 1200f), 3_000)), on(up))
    }

    @Test
    fun dragBecomesLiveStroke() {
        on(InputMsg.Move(0.5, 0.5), down)
        t += 200
        assertEquals(listOf(Gesture.StrokeStart(Px(540f, 1200f), Px(540f, 1440f), 200)), on(InputMsg.Move(0.5, 0.6)))
        t += 10
        assertEquals(emptyList<Gesture>(), on(InputMsg.Move(0.5, 0.65)))
        t += 40
        assertEquals(listOf(Gesture.StrokeMove(Px(540f, 1680f), 50)), on(InputMsg.Move(0.5, 0.7)))
        assertEquals(listOf(Gesture.StrokeEnd(Px(540f, 1680f))), on(up))
    }

    @Test
    fun smallJitterIsStillTap() {
        on(InputMsg.Move(0.5, 0.5), down)
        on(InputMsg.Move(0.5 + 10.0 / 1080, 0.5)) // 10 px < 21,6 px eşik
        t += 100
        assertEquals(listOf(Gesture.Tap(Px(540f, 1200f))), on(up))
    }

    @Test
    fun wheelScrolls() {
        on(InputMsg.Move(0.5, 0.5))
        assertEquals(listOf(Gesture.Scroll(Px(540f, 1200f), 240f)), on(InputMsg.Wheel(0, 120)))
        assertEquals(listOf(Gesture.Scroll(Px(540f, 1200f), -480f)), on(InputMsg.Wheel(0, -240)))
        assertEquals(emptyList<Gesture>(), on(InputMsg.Wheel(120, 0)))
    }

    @Test
    fun rightIsBackMiddleIsHome() {
        assertEquals(listOf(Gesture.Global(GlobalAction.BACK)), on(InputMsg.Button("right", true)))
        assertEquals(emptyList<Gesture>(), on(InputMsg.Button("right", false)))
        assertEquals(listOf(Gesture.Global(GlobalAction.HOME)), on(InputMsg.Button("middle", true)))
        assertEquals(listOf(Gesture.Global(GlobalAction.BACK)), on(InputMsg.Key("Escape", true)))
    }

    @Test
    fun editKeysAndText() {
        assertEquals(listOf(Gesture.EditKey(Edit.BACKSPACE)), on(InputMsg.Key("Backspace", true)))
        assertEquals(emptyList<Gesture>(), on(InputMsg.Key("Backspace", false)))
        assertEquals(emptyList<Gesture>(), on(InputMsg.Key("KeyA", true)))
        assertEquals(listOf(Gesture.Text("ğü")), on(InputMsg.Text("ğü")))
        assertEquals(listOf(Gesture.EditKey(Edit.ENTER)), on(InputMsg.Key("NumpadEnter", true)))
        assertEquals(
            listOf(Edit.DELETE, Edit.ENTER, Edit.LEFT, Edit.RIGHT, Edit.HOME, Edit.END).map { Gesture.EditKey(it) },
            on(*listOf("Delete", "Enter", "ArrowLeft", "ArrowRight", "Home", "End").map { InputMsg.Key(it, true) }.toTypedArray()),
        )
    }

    @Test
    fun releaseAllEndsStroke() {
        assertEquals(emptyList<Gesture>(), on(InputMsg.ReleaseAll))
        on(InputMsg.Move(0.5, 0.5), down)
        t += 100
        on(InputMsg.Move(0.5, 0.6))
        assertEquals(listOf(Gesture.StrokeEnd(Px(540f, 1440f))), on(InputMsg.ReleaseAll))
        t += 100
        assertEquals(emptyList<Gesture>(), on(up), "bırakılmış vuruş yeniden bitmez")
    }

    @Test
    fun cancelEndsStroke() {
        assertEquals(emptyList<Gesture>(), m.cancel())
        on(InputMsg.Move(0.5, 0.5), down)
        t += 100
        on(InputMsg.Move(0.5, 0.6))
        assertEquals(listOf(Gesture.StrokeEnd(Px(540f, 1440f))), m.cancel())
        // Basılı ama vuruş başlamamışken iptal: bırakınca dokunma üretmez.
        on(down)
        m.cancel()
        assertEquals(emptyList<Gesture>(), on(up))
    }

    @Test
    fun upWithoutDownIgnored() {
        assertEquals(emptyList<Gesture>(), on(up))
    }

    @Test
    fun longHoldThenDragCapsStrokeDurations() {
        on(InputMsg.Move(0.5, 0.5), down)
        t += 70_000
        assertEquals(listOf(Gesture.StrokeStart(Px(540f, 1200f), Px(540f, 1440f), 3_000)), on(InputMsg.Move(0.5, 0.6)))
        t += 90_000
        assertEquals(listOf(Gesture.StrokeMove(Px(540f, 1680f), 1_000)), on(InputMsg.Move(0.5, 0.7)))
    }
}
