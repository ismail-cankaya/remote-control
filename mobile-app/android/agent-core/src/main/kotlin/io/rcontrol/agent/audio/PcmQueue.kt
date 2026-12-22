package io.rcontrol.agent.audio

import java.util.ArrayDeque

/**
 * Ağdan gelen sesin kısa bekleme kuyruğu. Çalma [targetBytes] dolunca başlar (ağ dalgalanması
 * sesi kesmesin); kuyruk [maxBytes]'ı aşarsa en eskiler atılıp hedefe inilir, böylece gecikme
 * birikmez. Kuyruk boşalırsa yeniden hedef kadar biriktirilir.
 */
class PcmQueue(private val targetBytes: Int, private val maxBytes: Int) {
    private val lock = Object()
    private val chunks = ArrayDeque<ByteArray>()
    private var size = 0
    private var ready = false
    private var closed = false

    init {
        require(targetBytes in 1..maxBytes)
    }

    fun put(chunk: ByteArray) {
        if (chunk.isEmpty()) return
        synchronized(lock) {
            if (closed) return
            chunks.add(chunk)
            size += chunk.size
            if (size > maxBytes) {
                while (chunks.size > 1 && size - chunks.first().size >= targetBytes) size -= chunks.removeFirst().size
            }
            if (size >= targetBytes) ready = true
            lock.notifyAll()
        }
    }

    /** Sıradaki parça; hazır değilse bekler. Kapanınca null. */
    fun take(): ByteArray? = synchronized(lock) {
        while (!closed && !ready) lock.wait()
        if (closed) return null
        val c = chunks.removeFirst()
        size -= c.size
        if (chunks.isEmpty()) ready = false
        c
    }

    fun close() = synchronized(lock) {
        closed = true
        chunks.clear()
        size = 0
        lock.notifyAll()
    }
}
