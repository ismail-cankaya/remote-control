package io.rcontrol.agent.screen

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** Giriş DataChannel'ı (`input`) mesajı (protocol/README.md §10). */
sealed interface InputMsg {
    /** 0–1'e sıkıştırılmış normalize konum. */
    data class Move(val x: Double, val y: Double) : InputMsg

    /** `b`: "left" | "right" | "middle". */
    data class Button(val b: String, val down: Boolean) : InputMsg
    data class Wheel(val dx: Int, val dy: Int) : InputMsg

    /** `code`: W3C `KeyboardEvent.code` ([KEY_CODES] içinde). */
    data class Key(val code: String, val down: Boolean) : InputMsg

    /** En çok [MAX_TEXT] kod noktası. */
    data class Text(val s: String) : InputMsg
    data object ReleaseAll : InputMsg
}

const val MAX_INPUT_BYTES = 4096
const val MAX_TEXT = 64

/** Ajanların tuş tablosu (windows-agent/internal/screen/input/keys.go ile aynı küme). */
val KEY_CODES: Set<String> = buildSet {
    addAll(
        listOf(
            "Escape", "Tab", "CapsLock", "Enter", "Backspace", "Space", "ControlLeft", "ControlRight",
            "ShiftLeft", "ShiftRight", "AltLeft", "AltRight", "MetaLeft", "MetaRight", "ContextMenu",
            "PrintScreen", "ScrollLock", "NumLock", "Insert", "Delete", "Home", "End", "PageUp", "PageDown",
            "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Minus", "Equal", "BracketLeft", "BracketRight",
            "Backslash", "Semicolon", "Quote", "Backquote", "Comma", "Period", "Slash", "IntlBackslash",
            "NumpadMultiply", "NumpadAdd", "NumpadSubtract", "NumpadDecimal", "NumpadDivide", "NumpadEnter",
        ),
    )
    for (c in 'A'..'Z') add("Key$c")
    for (d in 0..9) {
        add("Digit$d")
        add("Numpad$d")
    }
    for (f in 1..24) add("F$f")
}

/** §10 kurallarıyla çözer; geçersiz mesaj null (sessizce yok sayılır, bağlantı kapanmaz). */
fun parseInput(raw: String): InputMsg? {
    if (raw.toByteArray(Charsets.UTF_8).size > MAX_INPUT_BYTES) return null
    val m = runCatching { Json.parseToJsonElement(raw) }.getOrNull() as? JsonObject ?: return null
    return when (str(m["t"])) {
        "move" -> {
            val x = num(m["x"]) ?: return null
            val y = num(m["y"]) ?: return null
            InputMsg.Move(x.coerceIn(0.0, 1.0), y.coerceIn(0.0, 1.0))
        }
        "button" -> {
            val b = str(m["b"])?.takeIf { it == "left" || it == "right" || it == "middle" } ?: return null
            InputMsg.Button(b, bool(m["down"]) ?: return null)
        }
        "wheel" -> InputMsg.Wheel(int(m["dx"]) ?: return null, int(m["dy"]) ?: return null)
        "key" -> {
            val code = str(m["code"])?.takeIf { it in KEY_CODES } ?: return null
            InputMsg.Key(code, bool(m["down"]) ?: return null)
        }
        "text" -> {
            val s = str(m["s"]) ?: return null
            if (s.codePointCount(0, s.length) > MAX_TEXT) null else InputMsg.Text(s)
        }
        "releaseAll" -> InputMsg.ReleaseAll
        else -> null
    }
}

private fun prim(e: JsonElement?): JsonPrimitive? = e as? JsonPrimitive

private fun str(e: JsonElement?): String? = prim(e)?.takeIf { it.isString }?.content

private fun bool(e: JsonElement?): Boolean? = prim(e)?.takeIf { !it.isString }?.content?.let {
    when (it) {
        "true" -> true
        "false" -> false
        else -> null
    }
}

private fun num(e: JsonElement?): Double? {
    val p = prim(e)?.takeIf { !it.isString } ?: return null
    val c = p.content
    if (c.isEmpty() || !(c[0] == '-' || c[0].isDigit())) return null
    return c.toDoubleOrNull()?.takeIf { it.isFinite() }
}

private fun int(e: JsonElement?): Int? {
    val f = num(e) ?: return null
    if (f != Math.floor(f) || Math.abs(f) > (1 shl 20)) return null
    return f.toInt()
}
