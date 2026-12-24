package io.rcontrol.agent.child

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING

/** Telefonun kendisine özgü paketler; Android tarafı bulur. */
data class SystemPackages(
    /** Bu uygulama. */
    val own: String,
    /** Durum çubuğu, klavye, izin penceresi: açılması bir şey değiştirmez. */
    val neutral: Set<String>,
    /** Telefon ve acil arama: süre dolsa da açıktır. */
    val calls: Set<String>,
)

/**
 * Telefonun çocuk modu (5.9.0, ADR-0090): öndeki pencereye göre ekranın kapatılıp kapatılmayacağına
 * karar verir ve isteğe bağlı süreyi sayar. Android'e dokunmaz; süre duvar saatinden bağımsızdır.
 */
class ChildMode(private val file: File) {
    @Serializable
    data class Config(val apps: Set<String> = emptySet(), val minutes: Int = 0, val biometric: Boolean = false)

    @Serializable
    private data class Saved(val config: Config = Config(), val active: Boolean = false, val leftMs: Long = NO_LIMIT)

    private val json = Json { ignoreUnknownKeys = true }
    private var s = runCatching { json.decodeFromString<Saved>(file.readText()) }.getOrDefault(Saved())
    private var lastTick = NONE
    private var unsaved = 0L
    private var pending: Boolean? = null

    val config: Config @Synchronized get() = s.config
    val active: Boolean @Synchronized get() = s.active

    /** Kalan süre; sınır yoksa null. */
    val leftMs: Long? @Synchronized get() = s.leftMs.takeIf { it >= 0 }

    /** Ekran kapatılmalı mı. Yeniden başlayan süreç de kapalı başlar. */
    @get:Synchronized
    var covered = s.active
        private set

    /** Mod açıkken ayar değişmez. */
    @Synchronized
    fun configure(c: Config): Boolean {
        if (s.active || c.minutes !in 0..MAX_MINUTES) return false
        save(s.copy(config = c))
        return true
    }

    @Synchronized
    fun start(): Boolean {
        if (s.config.apps.isEmpty()) return false
        save(s.copy(active = true, leftMs = if (s.config.minutes > 0) s.config.minutes * 60_000L else NO_LIMIT))
        covered = true
        lastTick = NONE
        pending = null
        return true
    }

    @Synchronized
    fun stop() {
        save(s.copy(active = false, leftMs = NO_LIMIT))
        covered = false
    }

    /**
     * Süreyi işletir. [now] açılıştan beri geçen milisaniye; ekran kapalıyken süre işlemez.
     * Süre bitince ekran kapanır.
     */
    @Synchronized
    fun tick(now: Long, screenOn: Boolean) {
        val step = if (lastTick == NONE) 0 else (now - lastTick).coerceIn(0, MAX_STEP)
        lastTick = now
        if (!s.active || !screenOn || s.leftMs <= 0) return
        val left = (s.leftMs - step).coerceAtLeast(0)
        unsaved += step
        if (left == 0L || unsaved >= SAVE_EVERY) save(s.copy(leftMs = left)) else s = s.copy(leftMs = left)
        if (left == 0L) covered = true
    }

    private enum class Kind { NEUTRAL, OPEN, CLOSED }

    private fun kind(pkg: String, sys: SystemPackages) = when (pkg) {
        in sys.neutral -> Kind.NEUTRAL
        in sys.calls -> Kind.OPEN
        in s.config.apps -> if (s.leftMs == 0L) Kind.CLOSED else Kind.OPEN
        else -> Kind.CLOSED
    }

    /**
     * [pkg]'nin [cls] penceresi öne geldi. Kendi uygulamamızda yalnız etkinlikler sayılır: kapatan
     * ekranın kendisi de bu paketten pencere olayı üretir. [leaving]: çıkış onayı önde.
     */
    @Synchronized
    fun window(pkg: String, cls: String, sys: SystemPackages, leaving: Boolean) {
        if (!s.active) return
        val k = if (pkg != sys.own) kind(pkg, sys) else if (!cls.startsWith(sys.own)) return else if (leaving) Kind.OPEN else Kind.CLOSED
        if (k != Kind.NEUTRAL) {
            covered = k == Kind.CLOSED
            pending = null
        }
    }

    /**
     * Ekranda duran uygulama pencereleri (bölünmüş ekran ve küçük pencere dahil). Geçiş sırasında iki
     * uygulama birden görünebildiği için karar art arda iki kez aynı çıkınca uygulanır.
     */
    @Synchronized
    fun visible(pkgs: Set<String>, sys: SystemPackages, leaving: Boolean) {
        if (!s.active) return
        val kinds = pkgs.map { if (it == sys.own) (if (leaving) Kind.OPEN else Kind.CLOSED) else kind(it, sys) } - Kind.NEUTRAL
        if (kinds.isEmpty()) return
        val close = Kind.CLOSED in kinds
        if (pending == close) covered = close
        pending = close
    }

    private fun save(next: Saved) {
        val tmp = File(file.path + ".tmp")
        tmp.writeText(json.encodeToString(Saved.serializer(), next))
        Files.move(tmp.toPath(), file.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
        s = next
        unsaved = 0
    }

    companion object {
        const val MAX_MINUTES = 12 * 60
        private const val NO_LIMIT = -1L
        private const val NONE = Long.MIN_VALUE
        private const val SAVE_EVERY = 15_000L

        /** Uyuyan telefonda iki yoklama arası süreye yazılmaz. */
        private const val MAX_STEP = 5_000L
    }
}
