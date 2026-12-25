package io.rcontrol.agent.screen

import org.junit.jupiter.api.Assertions.assertArrayEquals
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class RecordFramesTest {
    private class Sink : RecordSink {
        override var open = false
        var pending = 0L
        val sent = mutableListOf<ByteArray>()
        override fun buffered() = pending
        override fun send(b: ByteArray) = sent.add(b)
    }

    @Test
    fun splitsAndResyncsOnKeyFrame() {
        val s = Sink()
        var t = 5_000L
        var asked = 0
        val r = RecordFrames(s, { t }, { asked++ })
        val key = ByteArray(RecordFrames.CHUNK + 10) { it.toByte() }
        val p = byteArrayOf(0, 0, 1, 0x41)

        r.frame(key, true) // kanal açılmadı
        s.open = true
        r.frame(p, false)
        assertEquals(0, s.sent.size)
        assertEquals(1, asked)

        r.frame(key, true)
        t += 300
        r.frame(p, false)
        assertEquals(listOf(5, 6, 3), s.sent.map { it[0].toInt() })
        assertArrayEquals(key, s.sent[0].drop(5).plus(s.sent[1].drop(5)).toByteArray())
        assertEquals(listOf(0, 0, 1, 44), s.sent[2].slice(1..4).map { it.toInt() })

        s.pending = RecordFrames.MAX_PENDING + 1
        r.frame(p, false)
        s.pending = 0
        r.frame(p, false)
        assertEquals(3, s.sent.size)
        assertEquals(2, asked)
        r.stop()
        r.frame(key, true)
        assertEquals(3, s.sent.size)
    }
}
