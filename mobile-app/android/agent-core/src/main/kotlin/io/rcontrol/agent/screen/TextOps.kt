package io.rcontrol.agent.screen

/** Odaktaki metin alanına uygulanacak düzenleme (ADR-0030 §7). */
sealed interface EditOp {
    data class Insert(val s: String) : EditOp
    data class Key(val k: Edit) : EditOp
}

/**
 * [op]'u [text]'e uygular; seçim [selStart]..[selEnd] (ters olabilir, -1: imleç yok → sonda).
 * Dönen çift (yeni metin, imleç). Vekil çiftler (emoji) tek karakter sayılır.
 */
fun applyEdit(text: String, selStart: Int, selEnd: Int, op: EditOp): Pair<String, Int> {
    val n = text.length
    var a = if (selStart < 0) n else selStart.coerceIn(0, n)
    var b = if (selEnd < 0) n else selEnd.coerceIn(0, n)
    if (a > b) a = b.also { b = a }
    val sel = a != b
    fun replace(s: String) = (text.substring(0, a) + s + text.substring(b)) to (a + s.length)
    return when (op) {
        is EditOp.Insert -> replace(op.s)
        is EditOp.Key -> when (op.k) {
            Edit.ENTER -> replace("\n")
            Edit.BACKSPACE -> when {
                sel -> replace("")
                a == 0 -> text to 0
                else -> {
                    val from = text.offsetByCodePoints(a, -1)
                    (text.substring(0, from) + text.substring(a)) to from
                }
            }
            Edit.DELETE -> when {
                sel -> replace("")
                a == n -> text to n
                else -> (text.substring(0, a) + text.substring(text.offsetByCodePoints(a, 1))) to a
            }
            Edit.LEFT -> text to if (sel || a == 0) a else text.offsetByCodePoints(a, -1)
            Edit.RIGHT -> text to if (sel) b else if (b == n) n else text.offsetByCodePoints(b, 1)
            Edit.HOME -> text to 0
            Edit.END -> text to n
        }
    }
}

/** Otomatik onay tıklaması (ADR-0031): yalnız kurulmuş süre içinde ve izinli pakette. */
fun shouldClick(pkg: String, nowMs: Long, armedUntilMs: Long, allowed: Set<String>): Boolean =
    nowMs <= armedUntilMs && pkg in allowed
