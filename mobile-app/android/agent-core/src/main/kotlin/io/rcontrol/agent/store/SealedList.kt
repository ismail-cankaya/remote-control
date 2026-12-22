package io.rcontrol.agent.store

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.security.GeneralSecurityException

/** Dosyayı şifreleyip çözer (Android'de Keystore anahtarıyla). */
interface Sealer {
    fun seal(plain: ByteArray): ByteArray

    /** Çözülemezse [GeneralSecurityException]. */
    fun open(sealed: ByteArray): ByteArray
}

/**
 * Bilgisayar başına bir kayıt tutan şifreli dosya: kayıtlar token içerir ve uygulama açılmadan
 * okunur. Dosya okunamazsa liste boştur.
 */
open class SealedList<T>(
    private val file: File,
    private val sealer: Sealer,
    serializer: KSerializer<T>,
    private val id: (T) -> String,
) {
    private val json = Json { ignoreUnknownKeys = true }
    private val format = ListSerializer(serializer)

    @Synchronized
    fun list(): List<T> = try {
        if (!file.exists()) emptyList() else json.decodeFromString(format, sealer.open(file.readBytes()).decodeToString())
    } catch (_: IOException) {
        emptyList()
    } catch (_: GeneralSecurityException) {
        emptyList()
    } catch (_: IllegalArgumentException) { // bozuk JSON
        emptyList()
    }

    fun get(deviceId: String): T? = list().firstOrNull { id(it) == deviceId }

    @Synchronized
    fun put(entry: T) = write(list().filter { id(it) != id(entry) } + entry)

    @Synchronized
    fun remove(deviceId: String) = write(list().filter { id(it) != deviceId })

    /** Kayıt hâlâ varsa değiştirir; arada kapatılmışsa geri getirmez. */
    @Synchronized
    fun update(deviceId: String, change: (T) -> T) {
        get(deviceId)?.let { put(change(it)) }
    }

    /** Bütün kayıtları dönüştürür; null dönen silinir. */
    @Synchronized
    fun rewrite(change: (T) -> T?) {
        val old = list()
        val next = old.mapNotNull(change)
        if (next != old) write(next)
    }

    private fun write(entries: List<T>) {
        if (entries.isEmpty()) {
            file.delete()
            return
        }
        val tmp = File(file.path + ".tmp")
        tmp.writeBytes(sealer.seal(json.encodeToString(format, entries).encodeToByteArray()))
        Files.move(tmp.toPath(), file.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
    }
}
