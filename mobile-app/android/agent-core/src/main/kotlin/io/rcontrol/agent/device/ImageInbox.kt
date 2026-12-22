package io.rcontrol.agent.device

import java.io.ByteArrayOutputStream

/** Pano görselinin parçalarını birleştirir (ADR-0053). Aynı anda tek aktarım tutulur. */
class ImageInbox {
    private class Transfer(val id: String, val size: Int) {
        val data = ByteArrayOutputStream(size)
    }

    private var current: Transfer? = null

    /** Son parça gelince bütün görseli döner; sıra bozulduysa [IllegalArgumentException]. */
    @Synchronized
    fun add(id: String, offset: Int, size: Int, chunk: ByteArray): ByteArray? {
        require(size in 1..MAX_BYTES) { "size 1 bayt - 16 MiB olmalı" }
        if (offset == 0) current = Transfer(id, size)
        val t = current
        require(t != null && t.id == id && t.size == size && t.data.size() == offset && chunk.isNotEmpty() && offset + chunk.size <= size) {
            "parça sırası bozuk"
        }
        t.data.write(chunk)
        if (t.data.size() < size) return null
        current = null
        return t.data.toByteArray()
    }

    /** Bağlantı koptu: yarım kalan bellekte durmaz. */
    @Synchronized
    fun drop(id: String) {
        if (current?.id == id) current = null
    }

    companion object {
        const val MAX_BYTES = 16 shl 20
    }
}
