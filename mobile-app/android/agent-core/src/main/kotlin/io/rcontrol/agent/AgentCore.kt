package io.rcontrol.agent

import io.rcontrol.agent.alerts.AlertHub
import io.rcontrol.agent.calls.CallHub
import io.rcontrol.agent.calls.CallRouter
import io.rcontrol.agent.camera.CameraManager
import io.rcontrol.agent.camera.CameraPort
import io.rcontrol.agent.camera.CameraRouter
import io.rcontrol.agent.device.DeviceRouter
import io.rcontrol.agent.device.PhoneTimePort
import io.rcontrol.agent.device.PhoneTimeRouter
import io.rcontrol.agent.device.Platform
import io.rcontrol.agent.fs.FsOps
import io.rcontrol.agent.fs.FsRouter
import io.rcontrol.agent.fs.Root
import io.rcontrol.agent.identity.KeyMaterial
import io.rcontrol.agent.lock.LockManager
import io.rcontrol.agent.lock.LockRouter
import io.rcontrol.agent.lock.PhoneLock
import io.rcontrol.agent.netguard.GUARD_ABSENT
import io.rcontrol.agent.netguard.GuardBridge
import io.rcontrol.agent.netguard.GuardEngine
import io.rcontrol.agent.netguard.GuardRouter
import io.rcontrol.agent.netguard.GuardVault
import io.rcontrol.agent.notify.NotificationHub
import io.rcontrol.agent.notify.NotificationRouter
import io.rcontrol.agent.pairing.AdminApi
import io.rcontrol.agent.pairing.AdminEvent
import io.rcontrol.agent.pairing.JsonFilePairedStore
import io.rcontrol.agent.pairing.PairingRouter
import io.rcontrol.agent.pairing.PairingSession
import io.rcontrol.agent.pairing.clientIdForToken
import io.rcontrol.agent.pairing.helloClient
import io.rcontrol.agent.protocol.Event
import io.rcontrol.agent.screen.GestureSink
import io.rcontrol.agent.screen.ScreenManager
import io.rcontrol.agent.screen.ScreenPort
import io.rcontrol.agent.screen.ScreenRouter
import io.rcontrol.agent.screen.ScreenSettings
import io.rcontrol.agent.server.AgentServer
import io.rcontrol.agent.server.ConnectionContext
import io.rcontrol.agent.server.HelloHandler
import io.rcontrol.agent.server.HttpRoutes
import io.rcontrol.agent.server.ServerConfig
import io.rcontrol.agent.transfer.ActivityTracker
import io.rcontrol.agent.transfer.FilesHandler
import io.rcontrol.agent.transfer.PreviewMaker
import io.rcontrol.agent.transfer.UploadIndex
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.cancelChildren
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import java.nio.file.Files
import java.nio.file.Path
import java.security.SecureRandom
import java.time.Instant
import kotlin.time.Duration.Companion.hours

/**
 * Ajan çekirdeğinin kurulumu: eşleştirme → cihaz → dosya yönlendiricileri, `/files`, TLS sunucusu
 * ve yönetim API'si. Android servisi ve JVM test ajanı aynı kurulumu kullanır; platforma özgü
 * olan yalnız [platform], [key], kökler, [activity] ve ekran yayını ([screen], [gestures],
 * [screenSettings]; [screen] null ise `screen.*` desteklenmez) ve
 * [notifications] (null ise `notification.*` desteklenmez), [calls] (null ise `call.*` desteklenmez) ve
 * [camera] (null ise `camera.*` desteklenmez) ve [guardEngine] (null ise `netguard` desteklenmez)'dir. Veriler [dataDir]'dedir
 * (`paired.json`, `uploads.json`) ve [dataDir] dosya işlemlerine her zaman yasaktır.
 */
class AgentCore(
    private val dataDir: Path,
    private val key: KeyMaterial,
    private val platform: Platform,
    roots: () -> List<Root>,
    forbidden: List<Path> = emptyList(),
    onChanged: (List<Path>) -> Unit = {},
    activity: ActivityTracker,
    host: String = "0.0.0.0",
    port: Int = 47800,
    private val hostIp: () -> String?,
    random: SecureRandom = SecureRandom(),
    screen: ScreenPort? = null,
    gestures: GestureSink = GestureSink { false },
    screenSettings: ScreenSettings = ScreenSettings.OFF,
    private val notifications: NotificationHub? = null,
    /** Bluetooth dinleyicisi için yerel ikinci kapı (ADR-0042). */
    bluetooth: Boolean = false,
    private val calls: CallHub? = null,
    camera: CameraPort? = null,
    guardEngine: GuardEngine? = null,
    /** Fotoğrafların küçük hali; null ise `/files/preview` yoktur (ADR-0104). */
    previews: PreviewMaker? = null,
    /** Ayar kilidi; ajan kapalıyken de geçerlidir (ADR-0108). */
    val lock: PhoneLock = PhoneLock(dataDir.toFile()),
    /** Dijital dengenin günlük süresi; null ise `balance.phone` desteklenmez (ADR-0111). */
    time: PhoneTimePort? = null,
) {
    init {
        Files.createDirectories(dataDir)
    }

    val store = JsonFilePairedStore(dataDir.resolve("paired.json"))
    val session = PairingSession(key.fingerprint, Instant::now, random)
    val fs = FsOps(forbidden = forbidden + listOf(dataDir), roots = roots, onChanged = onChanged) // Path bir Iterable: listOf şart
    /** Ekran yayınının uzun ömürlü kapsamı; [stop] yalnız çocuklarını iptal eder. */
    private val screenScope = CoroutineScope(
        SupervisorJob() + Dispatchers.Default +
            CoroutineExceptionHandler { _, e -> System.err.println("ekran yayını hatası: $e") },
    )
    private val screens = screen?.let {
        ScreenManager(it, gestures, screenSettings, screenScope, System::currentTimeMillis, viewerName = ::clientName)
    }

    /** Telefon kamerası; arayüz ve ön plan servisi buradan başlatıp izler (ADR-0061). */
    val camera = camera?.let { CameraManager(it, screenScope) }

    private fun clientName(c: ConnectionContext) =
        store.all().firstOrNull { it.clientId == c.clientId }?.let { if (it.guest) platform.guestName(it.name) else it.name } ?: "Kumanda"

    private val alerts = AlertHub(store::clientIdForToken)
    private val guardChanges = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

    /** Telefonun başındaki sayfa için: Güvenlik ağının durumu ya da yöneticisi değişti. */
    val guardChanged: SharedFlow<Unit> get() = guardChanges
    private val guardBridge: GuardBridge? = guardEngine?.let {
        GuardBridge(
            it, dataDir.resolve("netguard-managers.json").toFile(),
            paired = { store.list().map { c -> c.clientId to c.name } },
            changed = ::tellGuard,
            alert = alerts::guard,
            removed = { guard.reset() },
        )
    }
    private val guardPresent = guardBridge?.let { MutableStateFlow(it.info.state != GUARD_ABSENT) }

    /** Kilidin uyarısı yönetenlere gider. */
    fun lockAlert(to: List<LockManager>, what: String) =
        alerts.lock(to.map { it.id }.toSet(), what, platform.identity.deviceName)

    /** Yalnız eşleşmiş kumandalara; misafir görmez. */
    private fun tellLock() = server.connections.filter { it.clientId != null && !it.guest }.forEach { c ->
        screenScope.launch { runCatching { c.send(Event("lock.changed", JsonObject(emptyMap()))) } }
    }

    /** `netguard.*`; telefonun başındaki sayfa [GuardRouter.local]'ı kullanır (ADR-0087). */
    val guard: GuardRouter = GuardRouter(
        guardBridge, GuardVault(dataDir.toFile()), store, { platform.identity.deviceId },
        CallRouter(
            calls,
            platform::permissions,
            ScreenRouter(screens, CameraRouter(this.camera, FsRouter(fs, { platform.permissions().allFiles }))),
        ),
    )

    /** Yalnız [to]'daki kumandalara; olay içerik taşımaz. */
    private fun tellGuard(to: Set<String>) {
        guardBridge?.let { guardPresent?.value = it.info.state != GUARD_ABSENT }
        guardChanges.tryEmit(Unit)
        server.connections.filter { it.clientId in to }.forEach { c ->
            screenScope.launch { runCatching { c.send(Event("netguard.changed", JsonObject(emptyMap()))) } }
        }
    }

    private val device = DeviceRouter(
        platform,
        NotificationRouter(
            notifications,
            platform::permissions,
            LockRouter(lock, store, ::lockAlert, PhoneTimeRouter(time, guard)),
        ),
        screen = screen != null,
        notify = notifications != null,
        clientName = ::clientName,
        calls = calls != null,
        camera = this.camera,
        guard = guardPresent,
        time = time != null,
    )
    private val files = FilesHandler(fs, store, UploadIndex(dataDir.resolve("uploads.json")), activity, previews = previews)
    private val server = AgentServer(
        ServerConfig(host, port, bluetooth = bluetooth),
        key,
        HelloHandler({ platform.identity }, store::helloClient),
        PairingRouter(session, store, { platform.identity }, Instant::now, device),
        HttpRoutes {
            files.install(it)
            alerts.install(it)
        },
        activity,
        guestExpired = { c ->
            c.clientId?.let(store::removeGuest)
            screens?.expire(c)
        },
    )
    private var scope: CoroutineScope? = null

    /** Eşleşmiş açık bağlantı sayısı. */
    val pairedCount: StateFlow<Int> get() = server.pairedCount

    /** [start] sonrası dolu. */
    lateinit var admin: AdminApi
        private set

    /** Bluetooth bağlantılarının aktarılacağı yerel kapı ([start] sonrası). */
    val bluetoothPort: Int get() = server.bluetoothPort

    /** Dinlenen port ([start] sonrası). */
    var port: Int = 0
        private set

    /** Sunucuyu başlatır; iptal edilen kumandanın bağlantıları kapanır, yarım yüklemeler saatlik temizlenir. */
    suspend fun start(): Int {
        store.addRevokeListener { id ->
            notifications?.unsubscribeClient(id)
            calls?.unsubscribeClient(id)
            server.closeClient(id)
            files.cancelClient(id)
            guard.forget(id)
            lock.forget(id)
            guardBridge?.refresh()
            this.camera?.let { c -> screenScope.launch { c.clientRevoked(id) } }
        }
        port = server.start()
        admin = AdminApi(session, store, { platform.identity }, key.fingerprint, hostIp, port)
        val s = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        scope = s
        s.launch { device.broadcastCapabilityChanges { server.connections } }
        s.launch {
            var was = lock.on
            lock.changes.collect {
                // Kilitten önce açılmış eşleştirme kodu geçersiz olur.
                if (lock.on && !was) runCatching { session.cancel() }
                was = lock.on
                if (lock.closed("camera")) camera?.disable()
                tellLock()
            }
        }
        guardBridge?.let { g ->
            g.start(s)
            s.launch { session.events.collect { if (it is AdminEvent.Completed) g.refresh() } }
        }
        s.launch {
            while (true) {
                runCatching { files.cleanup() }
                delay(1.hours)
            }
        }
        return port
    }

    suspend fun stop() {
        scope?.cancel()
        scope = null
        camera?.disable()
        screenScope.coroutineContext.cancelChildren()
        notifications?.unsubscribeAll()
        calls?.unsubscribeAll()
        runCatching { session.cancel() }
        server.stop()
    }
}
