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
import android.util.Log
import io.rcontrol.agent.AgentCore
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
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
 */
class AgentService : Service() {
    private var scope: CoroutineScope? = null
    private var core: AgentCore? = null
    private var guard: WakeGuard? = null
    private var nsd: NsdAnnouncer? = null
    private var watcher: PermissionWatcher? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            AgentPrefs(this).enabled = false
            stopSelf()
            return START_NOT_STICKY
        }
        startForeground(NOTIFICATION_ID, notification(0), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        if (core == null) launchCore()
        return START_STICKY
    }

    private fun launchCore() {
        val s = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        scope = s
        s.launch {
            try {
                val prefs = AgentPrefs(this@AgentService)
                val storage = StorageRoots(applicationContext)
                val w = PermissionWatcher(applicationContext)
                kotlinx.coroutines.withContext(Dispatchers.Main) { w.start() }
                watcher = w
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
                )
                val port = c.start()
                core = c
                nsd = NsdAnnouncer(applicationContext).also {
                    it.start(platform.identity.deviceId, platform.identity.deviceName, HexFormat.of().formatHex(key.fingerprint), port)
                }
                _state.value = AgentState(running = true, port = port, connections = 0, core = c)
                c.pairedCount.collect { n ->
                    _state.value = _state.value.copy(connections = n)
                    getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification(n))
                }
            } catch (e: Exception) {
                Log.e(TAG, "ajan başlatılamadı", e)
                _state.value = AgentState(running = false, error = e.message ?: e.javaClass.simpleName)
                stopSelf()
            }
        }
    }

    override fun onDestroy() {
        nsd?.stop()
        core?.let { c -> runBlocking { runCatching { c.stop() } } }
        guard?.onServiceStop()
        watcher?.stop()
        scope?.cancel()
        core = null
        if (_state.value.error == null) _state.value = AgentState(running = false)
        super.onDestroy()
    }

    private fun notification(connections: Int): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, getString(R.string.agent_channel_name), NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, AgentService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(getString(R.string.agent_notification_title, connections))
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(null, getString(R.string.agent_stop), stop).build())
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

        private val _state = MutableStateFlow(AgentState())
        val state: StateFlow<AgentState> = _state.asStateFlow()

        /** Ajanın verileri (`paired.json`, `uploads.json`); yedeklenmez. */
        fun dataDir(ctx: Context): java.nio.file.Path = ctx.noBackupFilesDir.toPath().resolve("agent")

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
