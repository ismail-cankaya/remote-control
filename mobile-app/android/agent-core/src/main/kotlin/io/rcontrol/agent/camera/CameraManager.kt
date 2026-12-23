package io.rcontrol.agent.camera

import io.rcontrol.agent.device.CAP_AVAILABLE
import io.rcontrol.agent.device.CAP_NO_PERMISSION
import io.rcontrol.agent.device.CAP_UNSUPPORTED
import io.rcontrol.agent.protocol.ErrorCodes
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.screen.Ice
import io.rcontrol.agent.screen.reasonError
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.RpcException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.util.Collections
import java.util.WeakHashMap

enum class CameraPhase(val wire: String) {
    OFF("off"),

    /** Telefonda başlatıldı, PC bekleniyor; kamera donanımı kapalı. */
    READY("ready"),
    STREAMING("streaming"),
}

/** Telefon arayüzünün ve ön plan servisinin izlediği durum. */
data class CameraStatus(
    val phase: CameraPhase = CameraPhase.OFF,
    /** Kamerayı görebilecek tek kumanda. */
    val clientId: String? = null,
    val config: CameraConfig = CameraConfig(),
    /** Kapanış nedeni (`phone` | `client` | `connection` | `ice` | `timeout` | `camera_…` | `error`). */
    val ended: String? = null,
)

/**
 * Telefon kamerasının durum makinesi (ADR-0061, protocol/README.md §5.16). Kamera kapalı gelir ve
 * yalnız telefondaki [enable] ile, seçilen tek kumanda için açılır. Donanım o kumanda bağlanınca
 * çalışır. Yayın nasıl biterse bitsin kamera tümüyle kapanır: PC kendiliğinden yeniden açamaz.
 */
class CameraManager(
    private val port: CameraPort,
    private val scope: CoroutineScope,
    private val answerTimeoutMs: Long = 15_000,
    private val iceGraceMs: Long = 10_000,
    private val readyTimeoutMs: Long = 5 * 60_000,
) {
    /** Bir [enable] ile başlayan, tek yayınlık açılış. */
    private inner class Session(val clientId: String) {
        var owner: ConnectionContext? = null
        var media: CameraMedia? = null

        /** Süren açılış; kapanış onu keser ki donanım durdurmadan sonra açık kalmasın. */
        var opening: Job? = null
        @Volatile
        var connected = false
        var grace: Job? = null
        val ice = Channel<Ice>(Channel.UNLIMITED)
        val jobs = mutableListOf<Job>()

        /** Ayar değişiklikleri sırayla uygulanır. */
        val configLock = Mutex()
    }

    private val mutex = Mutex()
    private var session: Session? = null
    private val watched = Collections.newSetFromMap(WeakHashMap<ConnectionContext, Boolean>())
    private val _status = MutableStateFlow(CameraStatus())
    val status: StateFlow<CameraStatus> = _status.asStateFlow()

    fun facings(): Set<Facing> = port.facings()

    /** `camera.stream` yeteneği; yalnız seçilen kumandaya açık görünür. */
    fun capability(conn: ConnectionContext): String {
        val s = _status.value
        return when {
            port.facings().isEmpty() -> CAP_UNSUPPORTED
            s.phase != CameraPhase.OFF && s.clientId != null && s.clientId == conn.clientId -> CAP_AVAILABLE
            else -> CAP_NO_PERMISSION
        }
    }

    // --- Telefon tarafı ---

    /** Telefondaki **Kamerayı başlat**. Açıksa öncekini kapatıp yenisini hazırlar. */
    suspend fun enable(clientId: String, config: CameraConfig) {
        disable()
        mutex.withLock {
            val s = Session(clientId)
            session = s
            _status.value = CameraStatus(CameraPhase.READY, clientId, config)
            s.jobs += scope.launch {
                delay(readyTimeoutMs)
                if (mutex.withLock { s.owner == null }) end(s, "timeout")
            }
        }
    }

    /** Telefondaki **Durdur**. */
    suspend fun disable() {
        val s = mutex.withLock { session } ?: return
        end(s, "phone")
    }

    /** Telefondan ayar değişikliği (yalnız verilenler); süren yayında PC'ye `camera.changed` gider. */
    suspend fun configure(facing: Facing? = null, resolution: CameraResolution? = null, rotation: Int? = null) {
        val s = mutex.withLock { session } ?: return
        if (!apply(s, facing, resolution, rotation)) return
        val owner = mutex.withLock { s.owner.takeIf { s.media != null } } ?: return
        runCatching { owner.send(Event("camera.changed", describe(s))) }
    }

    /** Eşleşmesi kaldırılan kumanda kamerayı bekletmez. */
    suspend fun clientRevoked(clientId: String) {
        val s = mutex.withLock { session } ?: return
        if (s.clientId == clientId) end(s, "connection")
    }

    // --- PC tarafı ---

    suspend fun start(owner: ConnectionContext): JsonObject {
        val s = mutex.withLock {
            val s = session
            if (s == null || s.clientId != owner.clientId) throw notStarted()
            if (s.owner != null) throw reasonError(ErrorCodes.UNAVAILABLE, "Kamera zaten kullanılıyor", "busy")
            s.owner = owner
            if (watched.add(owner)) owner.invokeOnClose { scope.launch { connClosed(owner) } }
            s
        }
        try {
            // Açılırken gelen ayar değişikliği yayına yansısın diye aynı kilit altında.
            s.configLock.withLock {
                val media = openMedia(s)
                val ok = withContext(NonCancellable) {
                    mutex.withLock {
                        (session === s).also {
                            if (it) {
                                s.media = media
                                _status.value = _status.value.copy(phase = CameraPhase.STREAMING)
                                launchJobs(s)
                            }
                        }
                    }
                }
                if (!ok) {
                    media.close()
                    throw notStreaming()
                }
                return JsonObject(
                    describe(s) + buildJsonObject {
                        put("sdp", media.offerSdp)
                        put("encoder", media.encoder)
                    },
                )
            }
        } catch (e: RpcException) {
            throw e
        } catch (e: CancellationException) {
            withContext(NonCancellable) { end(s, "connection") }
            throw e
        } catch (e: CameraException) {
            end(s, e.reason, notify = false)
            throw cameraError(e)
        } catch (e: Exception) {
            end(s, "error", notify = false)
            throw RpcException(ErrorCodes.INTERNAL, "Kamera başlatılamadı (${e.javaClass.simpleName})")
        }
    }

    suspend fun answer(owner: ConnectionContext, sdp: String) {
        val media = owned(owner).media!!
        try {
            media.answer(sdp)
        } catch (e: IllegalArgumentException) {
            throw RpcException(ErrorCodes.INVALID_PARAMS, "SDP çözülemedi")
        } catch (e: CameraException) { // bu sırada kapandı
            throw notStreaming()
        }
    }

    suspend fun configure(owner: ConnectionContext, facing: Facing?, resolution: CameraResolution?, rotation: Int?): JsonObject {
        val s = owned(owner)
        if (facing != null && facing !in port.facings()) {
            throw reasonError(ErrorCodes.UNAVAILABLE, "Telefonda bu kamera yok", "camera_failed")
        }
        if (!apply(s, facing, resolution, rotation)) throw notStreaming()
        return describe(s)
    }

    suspend fun stop(owner: ConnectionContext) {
        val s = mutex.withLock { session?.takeIf { it.owner === owner } } ?: throw notStreaming()
        end(s, "client", notify = false)
    }

    // --- İç işler ---

    private suspend fun connClosed(owner: ConnectionContext) {
        val s = mutex.withLock { session?.takeIf { it.owner === owner } } ?: return
        end(s, "connection", notify = false)
    }

    private suspend fun owned(owner: ConnectionContext): Session =
        mutex.withLock { session?.takeIf { it.owner === owner && it.media != null } } ?: throw notStreaming()

    /**
     * Kamerayı açar. Açılış yarıda kesilirse (istek ya da oturum bitti) açılmış kamera kapatılır:
     * hiçbir yolda sahipsiz kalmaz.
     */
    private suspend fun openMedia(s: Session): CameraMedia {
        var made: CameraMedia? = null
        try {
            coroutineScope {
                val job = launch { made = port.open(_status.value.config, listener(s)) }
                val alive = mutex.withLock { (session === s).also { if (it) s.opening = job } }
                if (!alive) job.cancel()
            }
        } catch (t: Throwable) {
            runCatching { made?.close() }
            throw t
        }
        return made ?: throw notStreaming()
    }

    /** Yalnız verilen alanları değiştirir. Oturum bu sırada bittiyse false. */
    private suspend fun apply(s: Session, facing: Facing?, resolution: CameraResolution?, rotation: Int?): Boolean =
        s.configLock.withLock {
            val (alive, media) = mutex.withLock { (session === s) to s.media }
            if (!alive) return@withLock false
            val old = _status.value.config
            val next = CameraConfig(facing ?: old.facing, resolution ?: old.resolution, rotation ?: old.rotation)
            if (next == old) return@withLock true
            try {
                media?.configure(next)
            } catch (e: CameraException) {
                if (mutex.withLock { session !== s }) return@withLock false
                throw cameraError(e)
            }
            mutex.withLock {
                (session === s).also { if (it) _status.value = _status.value.copy(config = next) }
            }
        }

    private fun describe(s: Session): JsonObject {
        val c = _status.value.config
        val size = s.media?.size ?: c.resolution.size
        return buildJsonObject {
            put("width", size.width)
            put("height", size.height)
            put("fps", FPS)
            put("facing", c.facing.wire)
            put("resolution", c.resolution.wire)
            put("rotation", c.rotation)
        }
    }

    private fun listener(s: Session) = object : CameraListener {
        override fun onIce(st: Ice) {
            s.ice.trySend(st)
        }

        override fun onCameraLost() {
            scope.launch { end(s, "camera_lost") }
        }
    }

    private fun launchJobs(s: Session) {
        s.jobs += scope.launch { for (i in s.ice) onIce(s, i) }
        s.jobs += scope.launch {
            delay(answerTimeoutMs)
            if (!s.connected) end(s, "error")
        }
    }

    private suspend fun onIce(s: Session, i: Ice) {
        when (i) {
            Ice.CONNECTED -> {
                s.connected = true
                s.grace?.cancel()
                s.grace = null
            }
            Ice.DISCONNECTED -> if (s.grace == null) {
                s.grace = scope.launch {
                    delay(iceGraceMs)
                    end(s, "ice")
                }
            }
            Ice.FAILED, Ice.CLOSED -> end(s, "ice")
        }
    }

    /** Kamerayı tümüyle kapatır; [notify] ise sahibine `camera.stopped` gider. */
    private suspend fun end(s: Session, reason: String, notify: Boolean = true) = withContext(NonCancellable) {
        val media = mutex.withLock {
            if (session !== s) return@withContext
            session = null
            _status.value = _status.value.copy(phase = CameraPhase.OFF, clientId = null, ended = reason)
            s.media
        }
        s.opening?.cancelAndJoin()
        runCatching { media?.close() }
        val owner = s.owner
        if (notify && owner != null) {
            runCatching { owner.send(Event("camera.stopped", buildJsonObject { put("reason", reason) })) }
        }
        s.ice.close()
        s.grace?.cancel()
        s.jobs.forEach { it.cancel() }
    }

    private fun cameraError(e: CameraException) = reasonError(
        if (e.reason == "camera_permission") ErrorCodes.PERMISSION_DENIED else ErrorCodes.UNAVAILABLE,
        e.message ?: "Kamera açılamadı",
        e.reason,
    )

    private fun notStarted() = reasonError(ErrorCodes.PERMISSION_DENIED, "Kamera telefonda başlatılmadı", "camera_not_started")
    private fun notStreaming() = reasonError(ErrorCodes.UNAVAILABLE, "Kamera yayını yok", "not_streaming")

    companion object {
        const val FPS = 30
    }
}
