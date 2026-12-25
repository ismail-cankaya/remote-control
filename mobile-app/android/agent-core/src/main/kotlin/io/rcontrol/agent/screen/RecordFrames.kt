package io.rcontrol.agent.screen

/** Kaydın yazıldığı `record` DataChannel'ı. */
interface RecordSink {
    val open: Boolean
    fun buffered(): Long
    fun send(b: ByteArray): Boolean
}

/**
 * Yayının H.264 karelerini kayıt mesajlarına böler (protocol/README.md §5.10 "Kayıt", ADR-0096);
 * biçim ajanın Go tarafıyla aynıdır. Kareler ilk anahtar kareden başlar; izleyen yavaş kalırsa
 * atlanır ve yeni bir anahtar kare istenir ([needKey]), çünkü telefon kendiliğinden üretmez.
 */
class RecordFrames(private val sink: RecordSink, private val now: () -> Long, private val needKey: () -> Unit) {
    private var start = -1L
    private var synced = false
    private var stopped = false

    @Synchronized
    fun frame(au: ByteArray, key: Boolean) {
        if (stopped) return
        if (!sink.open || sink.buffered() > MAX_PENDING) {
            synced = false
            return
        }
        if (!key && !synced) return needKey()
        val t = now()
        if (start < 0) start = t
        synced = true
        val ms = (t - start).toInt()
        var i = 0
        while (i < au.size) {
            val end = minOf(i + CHUNK, au.size)
            val m = ByteArray(HEADER + end - i)
            m[0] = ((if (i == 0) FIRST else 0) or (if (end == au.size) LAST else 0) or (if (key) KEY else 0)).toByte()
            for (k in 0..3) m[1 + k] = (ms ushr (24 - 8 * k)).toByte()
            au.copyInto(m, HEADER, i, end)
            if (!sink.send(m)) {
                synced = false
                return
            }
            i = end
        }
    }

    /** Döndükten sonra kanala bir şey yazılmaz. */
    @Synchronized
    fun stop() {
        stopped = true
    }

    companion object {
        const val FIRST = 1
        const val LAST = 2
        const val KEY = 4
        const val HEADER = 5
        const val CHUNK = 32 * 1024
        const val MAX_PENDING = 8L * 1024 * 1024
    }
}
