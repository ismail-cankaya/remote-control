package io.rcontrol.agent.lock

import io.rcontrol.agent.netguard.GuardVault
import io.rcontrol.agent.netguard.PasswordResult
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.invalidParams
import io.rcontrol.agent.server.optBool
import io.rcontrol.agent.server.string
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.security.SecureRandom
import java.time.Instant
import java.time.temporal.ChronoUnit

/** Kilidi yöneten kumanda. */
@Serializable
data class LockManager(val id: String, val name: String)

/**
 * Telefonun ayar kilidi (ADR-0108). Kumanda ister, telefonda bir kez onaylanır. Kilitliyken
 * uzaktan kontrol ayarları yalnız yöneten izin verince değişir; kurtarma kodu kilidi kaldırır.
 * Ajan kapalıyken de geçerlidir, bu yüzden [AgentCore][io.rcontrol.agent.AgentCore]'dan uzun yaşar.
 */
class PhoneLock(
    dir: File,
    /** Uyku dahil geçen süre (ms). */
    private val clock: () -> Long = { System.nanoTime() / 1_000_000 },
    private val now: () -> Instant = Instant::now,
    private val random: SecureRandom = SecureRandom(),
    /** Kodun özeti ve deneme sayacı. */
    private val vault: GuardVault = GuardVault(dir, name = "lock-code"),
) {
    /** [managers]'ın ilki kilidi kurandır; boşsa eşleşmesi kaldırılmış ve yedek kalmamıştır. */
    @Serializable
    private data class Data(
        val name: String,
        val managers: List<LockManager>,
        /** Ayarlarla birlikte kapanan işlevler (ADR-0109). */
        val functions: Set<String> = emptySet(),
    )

    private class Request(val from: LockManager, val until: Long, val at: Instant, val functions: Set<String>)

    private val file = File(dir, "lock.json")
    private val timers = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var d: Data? = runCatching { Json.decodeFromString<Data>(file.readText()) }.getOrNull()
    private var request: Request? = null
    private var asked: Long? = null
    private var denied: Long? = null
    private var permitUntil = 0L

    private val _changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)

    /** Kilit, istek ya da izin değişti. */
    val changes: SharedFlow<Unit> get() = _changes

    val on: Boolean @Synchronized get() = d != null
    val managers: List<LockManager> @Synchronized get() = d?.managers.orEmpty()

    /** Ayarlar şu an değiştirilemez: kilit var, izin yok. */
    val closed: Boolean @Synchronized get() = d != null && permitLeft() == 0L

    /** İşlev bu telefonda şu an kapalı. */
    @Synchronized
    fun closed(function: String): Boolean = closed && (function in d!!.functions || APP in d!!.functions)

    private fun permitLeft() = (permitUntil - clock()).coerceAtLeast(0)
    private fun pending() = request?.takeIf { it.until > clock() }
    private fun asking() = asked?.let { clock() - it < REQUEST_MS } == true
    private fun manages(id: String) = d?.managers.orEmpty().any { it.id == id }

    /** Telefonun başındaki değişiklik; kilitliyse `permission_denied` (`locked`). */
    fun require() {
        if (closed) throw locked("Bu ayar kilitli")
    }

    /** Yönetenin eşleşmesini izin de kaldıramaz: 10 dakikalık izin kalıcı olurdu. */
    @Synchronized
    fun requireRevoke(client: String) {
        require()
        if (manages(client)) throw locked("Kilidi yöneten cihaz kaldırılamaz")
    }

    /**
     * `lock.set`: onay ister. Kilidi zaten yönetenin isteği onaysız uygulanır; [functions] null ise
     * işlevler değişmez. İlk istekse true.
     */
    fun ask(from: LockManager, functions: Set<String>? = null) = edit {
        if (functions != null && !FUNCTIONS.containsAll(functions)) throw invalidParams("bilinmeyen işlev")
        when {
            manages(from.id) -> false.also { if (functions != null) save(d!!.copy(functions = functions)) }
            d?.managers.orEmpty().isNotEmpty() || pending()?.let { it.from.id != from.id } == true ->
                throw locked("Kilidi başka bir cihaz yönetiyor")
            else -> {
                request = Request(from, clock() + REQUEST_MS, now().plusMillis(REQUEST_MS), functions.orEmpty())
                later(REQUEST_MS)
                true
            }
        }
    }

    /** İsteyen vazgeçti. */
    fun cancel(client: String) = edit { if (request?.from?.id == client) request = null }

    /** Telefondaki yanıt; onaylandıysa kuran. */
    fun answer(approve: Boolean): LockManager? = edit {
        val r = pending() ?: throw none()
        request = null
        if (!approve) return@edit null
        save(Data(r.from.name, listOf(r.from), r.functions))
        r.from
    }

    /** Telefonun başındaki izin ister; yeni istekse true. */
    fun askPermit(): Boolean = edit {
        if (!closed) throw none()
        if (denied?.let { clock() - it < PAUSE_MS } == true) {
            throw RpcException(ErrorCodes.CONFLICT, "İzin az önce reddedildi", reason("too_soon"))
        }
        if (asking()) false else true.also { asked = clock() }
    }

    /** [allow]: 10 dakika izin; değilse istek reddedilir ya da süren izin biter. */
    fun permit(by: String, allow: Boolean) = managed(by) {
        if (allow) {
            permitUntil = clock() + PERMIT_MS
            later(PERMIT_MS)
        } else {
            if (asking()) denied = clock()
            permitUntil = 0
        }
        asked = null
    }

    /** Yeni kurtarma kodu; eskisi geçersiz olur. */
    fun newCode(by: String): String = managed(by) {
        (1..CODE_DIGITS).joinToString("") { "${random.nextInt(10)}" }.also(vault::setPassword)
    }

    /** Doğru kod kilidi kaldırır; yanlışları [GuardVault] sayar. Yönetenleri döner. */
    fun recover(code: String): List<LockManager> {
        if (!on || !vault.passwordSet) throw none()
        if (code.length > 128) throw invalidParams("kod çok uzun")
        when (val r = vault.check("phone", code.filter { it != ' ' && it != '-' })) {
            PasswordResult.Ok -> {}
            is PasswordResult.Wrong -> throw RpcException(
                ErrorCodes.PERMISSION_DENIED, "Kod yanlış",
                JsonObject(mapOf("reason" to JsonPrimitive("bad_password"), "remainingAttempts" to JsonPrimitive(r.remaining))),
            )
            is PasswordResult.Locked -> throw RpcException(
                ErrorCodes.UNAVAILABLE, "Çok fazla hatalı deneme; daha sonra yeniden deneyin",
                JsonObject(mapOf("reason" to JsonPrimitive("locked_out"), "retryAfter" to JsonPrimitive(r.retryAfterSeconds))),
            )
        }
        return edit { drop() }
    }

    /** Yöneten kilidi kaldırır. Yönetenleri döner. */
    fun remove(by: String): List<LockManager> = managed(by) { drop() }

    /** Yedek ekler ya da bir yöneteni çıkarır; son yöneten çıkarılamaz. */
    fun setManager(by: String, m: LockManager, on: Boolean) = managed(by) {
        val cur = d!!
        if (manages(m.id) != on) {
            if (if (on) cur.managers.size > MAX_BACKUPS else cur.managers.size == 1) {
                throw invalidParams("Yönetici eklenemiyor ya da son yönetici")
            }
            set(if (on) cur.managers + m else cur.managers.filter { it.id != m.id })
        }
    }

    /** Eşleşmesi kalkan kumanda: yerine yedek geçer, yedek yoksa kilit kalır. */
    fun forget(client: String) = edit {
        if (request?.from?.id == client) request = null
        if (manages(client)) set(managers.filter { it.id != client })
    }

    /** `lock.get`; [client] telefonun başında boştur. [paired] yedek yapılabilecekler. */
    @Synchronized
    fun view(client: String = "", paired: List<LockManager> = emptyList()): JsonObject = buildJsonObject {
        val cur = d
        val req = pending()
        fun p(k: String, v: String) = put(k, JsonPrimitive(v))
        fun b(k: String, v: Boolean) = put(k, JsonPrimitive(v))
        p("state", if (req != null) "pending" else if (cur != null) "on" else "off")
        b("phone", true)
        b("effective", cur != null)
        put("accounts", JsonArray(emptyList()))
        fun f(k: String, v: Set<String>?) = put(k, JsonArray(v.orEmpty().sorted().map(::JsonPrimitive)))
        f("known", FUNCTIONS)
        f("functions", req?.functions ?: cur?.functions)
        f("closed", FUNCTIONS.filterTo(mutableSetOf(), ::closed))
        if (req != null) {
            p("manager", req.from.name)
            b("mine", req.from.id == client)
            p("until", req.at.truncatedTo(ChronoUnit.SECONDS).toString())
        } else if (cur != null) {
            p("manager", cur.managers.firstOrNull()?.name ?: cur.name)
            b("mine", manages(client))
            if (cur.managers.isEmpty()) b("managerGone", true)
        }
        if (cur == null) return@buildJsonObject
        b("asking", asking())
        put("permitSeconds", JsonPrimitive((permitLeft() + 999) / 1000))
        b("recovery", vault.passwordSet)
        if (manages(client)) {
            fun list(l: List<LockManager>) = JsonArray(l.map {
                buildJsonObject {
                    put("id", JsonPrimitive(it.id))
                    put("name", JsonPrimitive(it.name))
                    put("self", JsonPrimitive(it.id == client))
                }
            })
            put("managers", list(cur.managers))
            put("devices", list(paired.filterNot { manages(it.id) }))
        }
    }

    /** Telefonun başındaki sayfa; kilidi yönetenlere [alert] ile haber gider. */
    fun local(method: String, p: JsonObject?, alert: (to: List<LockManager>, what: String) -> Unit): JsonObject {
        when (method) {
            "lock.get" -> {}
            "lock.answer" -> answer(p.optBool("approve") ?: throw invalidParams("approve gerekli"))?.let { alert(listOf(it), "on") }
            "lock.ask" -> if (askPermit()) alert(managers, "ask")
            "lock.recover" -> alert(recover(p.string("code")), "open")
            else -> throw RpcException(ErrorCodes.UNKNOWN_METHOD, "bilinmeyen metot: $method")
        }
        return view()
    }

    private fun drop(): List<LockManager> {
        val was = managers
        Files.deleteIfExists(file.toPath())
        d = null
        vault.reset()
        asked = null
        denied = null
        permitUntil = 0
        return was
    }

    private fun set(m: List<LockManager>) = save(d!!.copy(name = m.firstOrNull()?.name ?: d!!.name, managers = m))

    private fun save(next: Data) {
        file.parentFile.mkdirs()
        val tmp = File(file.path + ".tmp")
        tmp.writeText(Json.encodeToString(Data.serializer(), next))
        Files.move(tmp.toPath(), file.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
        d = next
    }

    private inline fun <T> edit(f: () -> T): T = synchronized(this, f).also { _changes.tryEmit(Unit) }

    private inline fun <T> managed(by: String, f: () -> T): T = edit {
        if (d == null) throw none()
        if (!manages(by)) throw locked("Kilidi başka bir cihaz yönetiyor")
        f()
    }

    /** Süre bitince ekranlar yenilensin; geçerliliğe saat bakar. */
    private fun later(ms: Long) {
        timers.launch {
            delay(ms + 50)
            _changes.tryEmit(Unit)
        }
    }

    private companion object {
        const val REQUEST_MS = 10 * 60_000L
        const val PERMIT_MS = 10 * 60_000L
        const val PAUSE_MS = 60_000L
        const val MAX_BACKUPS = 4
        const val CODE_DIGITS = 12

        /** Uygulamanın tamamı: yalnız kilit ekranı kalır (ADR-0110). */
        const val APP = "app"

        /** Bilgisayardakiyle aynı (`devicelock.Functions`). */
        val FUNCTIONS = setOf("screen", "files", "messages", "camera", "audio", "power", APP)

        fun reason(r: String) = JsonObject(mapOf("reason" to JsonPrimitive(r)))
        fun locked(message: String) = RpcException(ErrorCodes.PERMISSION_DENIED, message, reason("locked"))
        fun none() = invalidParams("Bekleyen istek ya da kilit yok")
    }
}
