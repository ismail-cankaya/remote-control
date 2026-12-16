package io.rcontrol.agent.transfer

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.time.Instant

/**
 * Yarım yüklemelerin kalıcı dizini (Go `partIndex` karşılığı): yalnız buradaki `.rcpart`
 * dosyaları temizlenir; devamda bildirilen toplam boyut buradakiyle karşılaştırılır.
 */
class UploadIndex(private val path: Path?, private val now: () -> Instant = Instant::now) {
    @Serializable
    private data class Info(val size: Long, val created: String)

    private val json = Json { ignoreUnknownKeys = true }
    private val parts: MutableMap<String, Info> = load()

    private fun load(): MutableMap<String, Info> {
        if (path == null || !Files.exists(path)) return mutableMapOf()
        return runCatching { json.decodeFromString<Map<String, Info>>(Files.readString(path)).toMutableMap() }
            .getOrElse { mutableMapOf() } // bozuk dizin yok sayılır
    }

    @Synchronized
    fun size(part: String): Long? = parts[part]?.size

    @Synchronized
    fun put(part: String, size: Long) {
        if (parts[part]?.size == size) return
        parts[part] = Info(size, now().toString())
        save()
    }

    @Synchronized
    fun remove(part: String) {
        if (parts.remove(part) != null) save()
    }

    @Synchronized
    fun entries(): List<String> = parts.keys.toList()

    private fun save() {
        val p = path ?: return
        runCatching {
            Files.createDirectories(p.toAbsolutePath().parent)
            val tmp = p.resolveSibling("${p.fileName}.tmp")
            Files.writeString(tmp, json.encodeToString(parts.toMap()))
            Files.move(tmp, p, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        }
    }
}
