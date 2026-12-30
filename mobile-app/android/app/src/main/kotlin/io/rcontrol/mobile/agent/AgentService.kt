package io.rcontrol.mobile.agent

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import io.rcontrol.agent.AgentCore
import io.rcontrol.agent.StartGuard
import io.rcontrol.agent.lock.PhoneLock
import io.rcontrol.mobile.camera.AndroidCameraPort
import io.rcontrol.mobile.screen.AndroidScreenPort
import io.rcontrol.mobile.screen.GestureExecutor
import io.rcontrol.mobile.screen.ProjectionHolder
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import java.net.Inet4Address
import java.util.HexFormat

/**
 * Telefondaki ajan (ADR-0024): `connectedDevice` türünde ön plan servisi. Açıkken bildirim
 * "Uzaktan kontrol açık · N bağlı cihaz" ve "Durdur" eylemi gösterir; 47800'de dinler, mDNS ile
 * duyurur, Wi-Fi kilitlerini tutar. CPU kilidi yalnız bağlı kumanda / süren aktarım varken.
 * Ekran paylaşılırken (ADR-0030 §13) tür `mediaProjection`'ı da içerir ve bildirim "Ekran
 * paylaşılıyor · <kumanda>" ya da "Ekran paylaşımı açık (beklemede)" olur; "Durdur" o zaman
 * paylaşımı durdurur.
 */
class AgentService : Service() {
    private var scope: CoroutineScope? = null

    /** Başlatma sürerken "Durdur" gelirse yarıda kalan çekirdeği de kapatır (port açık kalmaz). */
    private val starter = StartGuard<AgentCore> { it.stop() }
    private var guard: WakeGuard? = null
    private var nsd: NsdAnnouncer? = null
    private var watcher: PermissionWatcher? = null
    private var bluetooth: BluetoothListener? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        if (!PhoneRinger.ringing) PhoneRinger.restoreVolume(this)
        PhoneCalls.hub(this).refresh() // yarım kalmış susturma geri alınır
    }

    @Volatile
    private var projectionType = false

    /** Ön plan türüne mediaProjection'ı ekler/çıkarır (ADR-0030 §5). */
    private fun updateForeground() {
        val type = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE or
            (if (projectionType) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION else 0)
        startForeground(NOTIFICATION_ID, notification(), type)
    }

    @Volatile
    private var screenNote: ScreenNote? = null

    /** Ekran paylaşımı bildirimi; null: paylaşım yok. */
    sealed interface ScreenNote {
        data class Sharing(val viewer: String, val recording: Boolean = false) : ScreenNote
        data object Standby : ScreenNote
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP && lock(this).closed) {
            updateForeground() // kilitliyken bildirimden de durdurulamaz
            return START_STICKY
        }
        if (intent?.action == ACTION_STOP) {
            AgentPrefs(this).enabled = false
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_STOP_SCREEN) {
            // Projeksiyon durunca süren yayın `projection_revoked` ile biter.
            ProjectionHolder.stop()
            screenNote = null
            updateForeground()
            return START_STICKY
        }
        if (intent?.action == ACTION_STOP_RING) PhoneRinger.stop()
        updateForeground()
        if (!starter.active) launchCore()
        return START_STICKY
    }

    private fun launchCore() {
        val s = scope ?: CoroutineScope(SupervisorJob() + Dispatchers.IO).also { scope = it }
        // Ana iş parçacığında (onStartCommand): başlatma işi Main'e geçmesin — onDestroy ana
        // iş parçacığında bu işin bitmesini bekler, geçseydi kilitlenirdi.
        val w = watcher ?: PermissionWatcher(applicationContext).also { it.start(); watcher = it }
        starter.launch(s, onError = { e ->
            Log.e(TAG, "ajan başlatılamadı", e)
            _state.value = AgentState(running = false, error = e.message ?: e.javaClass.simpleName)
            stopSelf()
        }) {
            run {
                val prefs = AgentPrefs(this@AgentService)
                val storage = StorageRoots(applicationContext)
                val platform = AndroidPlatform(applicationContext, prefs, w, storage)
                val scanner = MediaScanNotifier(applicationContext)
                val key = KeystoreKeyMaterial.loadOrCreate(platform.identity.deviceName)
                val g = WakeGuard(applicationContext).also { it.onServiceStart() }
                guard = g
                val c = AgentCore(
                    dataDir = dataDir(applicationContext),
                    key = key,
                    platform = platform,
                    roots = storage::roots,
                    forbidden = storage.forbidden(),
                    onChanged = scanner::scan,
                    activity = g.activity,
                    hostIp = { lanIPv4(applicationContext) },
                    screen = AndroidScreenPort(applicationContext),
                    gestures = GestureExecutor,
                    screenSettings = prefs,
                    notifications = PhoneNotifications.hub(applicationContext),
                    bluetooth = true,
                    calls = PhoneCalls.hub(applicationContext),
                    camera = AndroidCameraPort(applicationContext),
                    guardEngine = BinderGuardEngine(applicationContext),
                    previews = PhotoPreviews,
                    lock = lock(applicationContext),
                    time = RcPhoneTime(applicationContext),
                )
                register(c)
                RcNotificationListener.ensureBound(applicationContext)
                val port = c.start()
                bluetooth = BluetoothListener(applicationContext, c.bluetoothPort)
                nsd = NsdAnnouncer(applicationContext).also {
                    it.start(platform.identity.deviceId, platform.identity.deviceName, HexFormat.of().formatHex(key.fingerprint), port)
                }
                _state.value = AgentState(running = true, port = port, connections = 0, core = c)
                // Kilitliyken bildirimde "Durdur" görünmez.
                s.launch { c.lock.changes.collect { getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification()) } }
                c.pairedCount.collect { n ->
                    _state.value = _state.value.copy(connections = n)
                    getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification())
                }
            }
        }
    }

    override fun onDestroy() {
        instance = null
        PhoneRinger.stop()
        // "Açık tut" açık olsa da ajan kapanınca projeksiyon bildirimsiz kalmaz (ADR-0031 §3).
        ProjectionHolder.stop()
        // Başlatma sürüyorsa iptal edilip beklenir, oluşmuş çekirdek kapatılır.
        runBlocking { starter.stop() }
        bluetooth?.stop()
        nsd?.stop()
        guard?.onServiceStop()
        watcher?.stop()
        scope?.cancel()
        if (_state.value.error == null) _state.value = AgentState(running = false)
        super.onDestroy()
    }

    private fun notification(): Notification {
        val connections = _state.value.connections
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, localized(R.string.agent_channel_name), NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val note = screenNote
        val stop = PendingIntent.getService(
            this, if (note == null) 1 else 2,
            Intent(this, AgentService::class.java).setAction(if (note == null) ACTION_STOP else ACTION_STOP_SCREEN),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val agentLine = localized(R.string.agent_notification_title, connections)
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(
                when (note) {
                    null -> agentLine
                    is ScreenNote.Sharing -> localized(
                        if (note.recording) R.string.screen_recording_title else R.string.screen_sharing_title, note.viewer,
                    )
                    ScreenNote.Standby -> localized(R.string.screen_standby_title)
                },
            )
            .apply { if (note != null) setContentText(agentLine) }
            .setContentIntent(open)
            .setOngoing(true)
            .apply {
                if (note != null || !lock(this@AgentService).closed) {
                    addAction(Notification.Action.Builder(null, localized(R.string.agent_stop), stop).build())
                }
            }
            .build()
    }

    /** Ajanın durumu (Task 11: platform kanalı `agent.status`). */
    data class AgentState(
        val running: Boolean = false,
        val port: Int = 0,
        val connections: Int = 0,
        val core: AgentCore? = null,
        val error: String? = null,
    )

    companion object {
        private const val TAG = "AgentService"
        private const val CHANNEL = "agent"
        private const val NOTIFICATION_ID = 47800
        private const val ACTION_STOP = "io.rcontrol.mobile.agent.STOP"
        internal const val ACTION_STOP_RING = "io.rcontrol.mobile.agent.STOP_RING"
        private const val ACTION_STOP_SCREEN = "io.rcontrol.mobile.agent.STOP_SCREEN"

        @Volatile
        private var instance: AgentService? = null

        /** Ajan çalışmıyorsa false (projeksiyon ön plan servisi olmadan alınamaz). */
        fun setProjectionForeground(on: Boolean): Boolean {
            val s = instance ?: return false
            s.projectionType = on
            if (!on) s.screenNote = null // projeksiyon bitti (telefonda ya da sistemce durduruldu)
            s.updateForeground()
            return true
        }

        /** Ekran paylaşımı bildirimini günceller (ajan çalışmıyorsa etkisiz). */
        fun setScreenNote(n: ScreenNote?) {
            val s = instance ?: return
            s.screenNote = n
            s.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, s.notification())
        }

        val running: Boolean get() = instance != null

        private val _state = MutableStateFlow(AgentState())
        val state: StateFlow<AgentState> = _state.asStateFlow()

        /** Ajanın verileri (`paired.json`, `uploads.json`); yedeklenmez. */
        fun dataDir(ctx: Context): java.nio.file.Path = ctx.noBackupFilesDir.toPath().resolve("agent")

        @Volatile
        private var lock: PhoneLock? = null

        /** Ayar kilidi; ajan kapalıyken de aynı nesnedir (ADR-0108). */
        fun lock(ctx: Context): PhoneLock = lock ?: synchronized(this) {
            lock ?: PhoneLock(dataDir(ctx).toFile().also { it.mkdirs() }, clock = SystemClock::elapsedRealtime).also { lock = it }
        }

        fun start(ctx: Context) {
            ctx.startForegroundService(Intent(ctx, AgentService::class.java))
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, AgentService::class.java))
        }

        /** Etkin ağın IPv4 adresi (QR'daki host); yoksa null → `admin.pairing.start` `unavailable`. */
        fun lanIPv4(ctx: Context): String? {
            val cm = ctx.getSystemService(ConnectivityManager::class.java)
            val lp: LinkProperties = cm.getLinkProperties(cm.activeNetwork) ?: return null
            return lp.linkAddresses.map { it.address }.firstOrNull { it is Inet4Address && !it.isLoopbackAddress }?.hostAddress
        }
    }
}
