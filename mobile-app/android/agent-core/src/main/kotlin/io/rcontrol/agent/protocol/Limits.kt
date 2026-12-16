package io.rcontrol.agent.protocol

/** Tek bir WebSocket mesajının en büyük boyutu (protocol/README.md §1). */
const val MAX_MESSAGE_BYTES: Int = 1 shl 20

/** JSON iç içe derinlik sınırı; kök nesne 1 sayılır. */
const val MAX_DEPTH: Int = 64

/** `id` üst sınırı: 2^53 − 1 (§2 "Alan kuralları"). */
const val MAX_ID: Long = 9007199254740991L

/**
 * Derinliği JSON ayrıştırmasından önce ham metin üzerinde denetler (§1 "Derinlik tanımı");
 * dize içindeki parantezler sayılmaz. Go `checkDepth` ile aynı algoritma.
 */
internal fun checkDepth(raw: String) {
    var depth = 0
    var inString = false
    var escaped = false
    for (c in raw) {
        if (inString) {
            when {
                escaped -> escaped = false
                c == '\\' -> escaped = true
                c == '"' -> inString = false
            }
            continue
        }
        when (c) {
            '"' -> inString = true
            '{', '[' -> if (++depth > MAX_DEPTH) throw invalid("iç içe derinlik $MAX_DEPTH sınırını aşıyor")
            '}', ']' -> depth--
        }
    }
}
