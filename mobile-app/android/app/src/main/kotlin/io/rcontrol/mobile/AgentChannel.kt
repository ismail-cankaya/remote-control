package io.rcontrol.mobile

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.device.Permissions
import io.rcontrol.agent.pairing.JsonFilePairedStore
import io.rcontrol.agent.pairing.OfflineAdmin
import io.rcontrol.agent.protocol.Codec
import io.rcontrol.agent.server.RpcException
import io.rcontrol.agent.server.string
import io.rcontrol.agent.update.UpdateManifest
import io.rcontrol.mobile.agent.AgentPrefs
import io.rcontrol.mobile.agent.CallActions
import io.rcontrol.mobile.agent.BinderGuardEngine
import io.rcontrol.mobile.agent.AppUpdater
import io.rcontrol.mobile.agent.GuardInstaller
import io.rcontrol.mobile.screen.AndroidScreenPort
import io.rcontrol.mobile.screen.ProjectionHolder
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.agent.PermissionWatcher
import io.rcontrol.mobile.agent.PhoneCalls
import io.rcontrol.mobile.agent.PhoneNotifications
import io.rcontrol.mobile.agent.RcNotificationListener
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.distinctUntilChangedBy
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * Flutter ↔ telefondaki ajan (Faz 4). MethodChannel `io.rcontrol.mobile/agent`:
 * - `admin` (JSON `{method, params}` → JSON sonuç): `admin.*` (§5.3). Ajan kapalıyken liste ve
 *   iptal dosyadan, eşleştirme `unavailable`. `netguard.*` (§5.24) ve `lock.*` (§5.25)
 *   telefonun başındaki sayfadır. Ayar kilidi kapalıyken [LOCKED] ve eşleşme değişiklikleri `locked` ile reddedilir. Hata → `PlatformException(code, message, data)`.
 * - `agent.status` → `{running, port, connections}`, `agent.setEnabled {enabled}`,
 *   `agent.permissions` → beş izin `granted|denied`, `agent.openPermission {name}`.
 * - `agent.notificationSettings` → `{enabled, actions, calls, access}`, `agent.setNotificationSharing {enabled}`,
 *   `agent.setCallSharing {enabled}` (gelen aramalar),
 *   `agent.notificationApps` → `[{package, label, muted}]`, `agent.setNotificationMuted {package, muted}`.
 * - `guard.setup` → `{wanted, installed?, running, percent?}`, `guard.install` → sonuç adı (ADR-0088),
 *   `guard.uninstall` → Android'in kaldırma penceresi açıldı mı (ADR-0089).
 * - `network.metered` → etkin ağ ölçülü mü (mobil veri uyarısı).
 * EventChannel `io.rcontrol.mobile/agent/events`: JSON `{event, data}` — `admin.*` olayları,
 * `netguard.changed`, `lock.changed`, `agent.statusChanged`, `agent.permissionsChanged`.
 */
class AgentChannel(private val activity: Activity) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val ctx = activity.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private var adminEvents: Job? = null
    private val guardInstaller = GuardInstaller(activity)
    private val updater = AppUpdater(activity)
    private val onPermissions: () -> Unit = { main.post { emit("agent.permissionsChanged") } }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHODS).setMethodCallHandler(this)
        EventChannel(messenger, EVENTS).setStreamHandler(this)
        PermissionWatcher.listeners += onPermissions
        // Durum değişimi → statusChanged; ajan açıldıkça yönetim olaylarını yeniden dinle.
        scope.launch {
            AgentService.state.distinctUntilChangedBy { Triple(it.running, it.connections, it.core) }.collect { st ->
                emit("agent.statusChanged")
                adminEvents?.cancel()
                adminEvents = st.core?.let { core ->
                    scope.launch {
                        launch { core.guardChanged.collect { emit("netguard.changed") } }
                        core.admin.events.collect { e -> sink?.success(Codec.encode(e)) }
                    }
                }
            }
        }
    }

    init {
        scope.launch { AgentService.lock(ctx).changes.collect { emit("lock.changed") } }
    }

    fun dispose() {
        PermissionWatcher.listeners -= onPermissions
        scope.cancel()
    }

    private fun emit(event: String) {
        sink?.success(buildJsonObject {
            put("event", JsonPrimitive(event))
            put("data", JsonObject(emptyMap()))
        }.toString())
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method in LOCKED && !(call.method == "agent.setEnabled" && call.argument<Boolean>("enabled") == true)) {
            try {
                AgentService.lock(ctx).require()
            } catch (e: RpcException) {
                return result.error(e.code, e.message, e.data?.toString())
            }
        }
        when (call.method) {
            "admin" -> scope.launch { admin(call.arguments as? String, result) }
            "agent.status" -> {
                val s = AgentService.state.value
                result.success(buildJsonObject {
                    put("running", JsonPrimitive(s.running))
                    put("port", JsonPrimitive(s.port))
                    put("connections", JsonPrimitive(s.connections))
                    s.error?.let { put("error", JsonPrimitive(it)) }
                }.toString())
            }
            "agent.setEnabled" -> {
                val on = call.argument<Boolean>("enabled") ?: return result.error("invalid_params", "enabled gerekli", null)
                AgentPrefs(ctx).enabled = on
                if (on) AgentService.start(ctx) else AgentService.stop(ctx)
                result.success(null)
            }
            "agent.screenSettings" -> result.success(screenSettingsJson())
            "agent.setScreenSettings" -> {
                val prefs = AgentPrefs(ctx)
                call.argument<Boolean>("keepSharing")?.let { keep ->
                    prefs.keepSharingEnabled = keep
                    // "Açık tut" kapatıldı ve yayın yok: beklemedeki projeksiyon hemen durur.
                    if (!keep && !AndroidScreenPort.streaming && ProjectionHolder.hasProjection()) {
                        ProjectionHolder.stop()
                        AgentService.setScreenNote(null)
                    }
                }
                call.argument<Boolean>("autoConsent")?.let { prefs.autoConsentEnabled = it }
                result.success(screenSettingsJson())
            }
            "agent.clipboardAllowed" -> result.success(AgentPrefs(ctx).clipboardEnabled)
            "agent.setClipboardAllowed" -> {
                val on = call.argument<Boolean>("allowed") ?: return result.error("invalid_params", "allowed gerekli", null)
                AgentPrefs(ctx).clipboardEnabled = on
                PermissionWatcher.notifyChanged() // bağlı kumandalara yeni yetenekler gider
                result.success(on)
            }
            "agent.findAllowed" -> result.success(AgentPrefs(ctx).findEnabled)
            "agent.setFindAllowed" -> {
                val on = call.argument<Boolean>("allowed") ?: return result.error("invalid_params", "allowed gerekli", null)
                AgentPrefs(ctx).findEnabled = on
                if (!on) io.rcontrol.mobile.agent.PhoneRinger.stop()
                PermissionWatcher.notifyChanged()
                result.success(on)
            }
            "agent.notificationSettings" -> result.success(notificationSettingsJson())
            "agent.setNotificationSharing" -> {
                val on = call.argument<Boolean>("enabled") ?: return result.error("invalid_params", "enabled gerekli", null)
                AgentPrefs(ctx).notificationSharing = on
                if (on) RcNotificationListener.ensureBound(ctx)
                PhoneNotifications.hub(ctx).refresh() // kapanınca abonelikler biter, liste silinir
                PermissionWatcher.notifyChanged()
                result.success(notificationSettingsJson())
            }
            "agent.setNotificationActions" -> {
                val on = call.argument<Boolean>("enabled") ?: return result.error("invalid_params", "enabled gerekli", null)
                AgentPrefs(ctx).notificationActions = on
                PhoneNotifications.hub(ctx).refresh() // düğmeler açık bildirimlerde görünür/kaybolur
                result.success(notificationSettingsJson())
            }
            "agent.setCallSharing" -> {
                val on = call.argument<Boolean>("enabled") ?: return result.error("invalid_params", "enabled gerekli", null)
                AgentPrefs(ctx).callSharing = on
                if (on) RcNotificationListener.ensureBound(ctx)
                PhoneCalls.hub(ctx).refresh() // kapanınca süren arama biter, zil geri gelir
                PermissionWatcher.notifyChanged()
                result.success(notificationSettingsJson())
            }
            "agent.setCallActions" -> {
                val on = call.argument<Boolean>("enabled") ?: return result.error("invalid_params", "enabled gerekli", null)
                AgentPrefs(ctx).callActions = on
                // Verilmezse yalnız düğmesini bildirimde sunan uygulamalarda çalışır.
                if (on && ctx.checkSelfPermission(CallActions.PERMISSION) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    activity.requestPermissions(arrayOf(CallActions.PERMISSION), REQUEST_CODE)
                }
                PhoneCalls.hub(ctx).refresh()
                result.success(notificationSettingsJson())
            }
            "agent.notificationApps" -> scope.launch {
                val apps = withContext(Dispatchers.IO) { PhoneNotifications.apps(ctx) }
                result.success(JsonArray(apps.map {
                    buildJsonObject {
                        put("package", JsonPrimitive(it.packageName))
                        put("label", JsonPrimitive(it.label))
                        put("muted", JsonPrimitive(it.muted))
                    }
                }).toString())
            }
            "agent.setNotificationMuted" -> {
                val pkg = call.argument<String>("package")
                val muted = call.argument<Boolean>("muted")
                if (pkg.isNullOrEmpty() || muted == null) return result.error("invalid_params", "package ve muted gerekli", null)
                AgentPrefs(ctx).muteNotifications(pkg, muted)
                PhoneNotifications.hub(ctx).refresh()
                PhoneCalls.hub(ctx).refresh() // kapatılan uygulamanın çalan araması da biter
                result.success(null)
            }
            "guard.setup" -> {
                val s = guardInstaller.state()
                result.success(buildJsonObject {
                    put("wanted", JsonPrimitive(GuardInstaller.VERSION))
                    s.installed?.let { put("installed", JsonPrimitive(it)) }
                    put("running", JsonPrimitive(s.running))
                    s.percent?.let { put("percent", JsonPrimitive(it)) }
                }.toString())
            }
            "guard.install" -> scope.launch { result.success(guardInstaller.install()) }
            "update.check" -> scope.launch { result.success(updateJson(updater.check())) }
            "update.state" -> result.success(updateJson(null))
            "update.install" -> scope.launch { result.success(updater.install()) }
            "guard.uninstall" -> result.success(guardInstaller.uninstall())
            "network.metered" ->
                result.success(ctx.getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered)
            "agent.permissions" -> result.success(permissionsJson(PermissionWatcher.read(ctx)))
            "agent.openPermission" -> {
                val name = call.argument<String>("name") ?: return result.error("invalid_params", "name gerekli", null)
                if (openPermission(name)) result.success(null) else result.error("invalid_params", "bilinmeyen izin: $name", null)
            }
            else -> result.notImplemented()
        }
    }

    /** `check` sonucu: bildirim, neden adı ya da (yalnız durum) null. */
    private fun updateJson(checked: Any?): String = buildJsonObject {
        put("current", JsonPrimitive(updater.current))
        put("running", JsonPrimitive(updater.running))
        updater.percent?.let { put("percent", JsonPrimitive(it)) }
        when (checked) {
            is UpdateManifest -> if (checked.newerThan(updater.current)) {
                put("latest", JsonPrimitive(checked.version))
                put("notes", JsonObject(checked.notes.mapValues { JsonPrimitive(it.value) }))
            }
            is String -> put("reason", JsonPrimitive(checked))
        }
    }.toString()

    private suspend fun admin(raw: String?, result: MethodChannel.Result) {
        try {
            val req = Json.parseToJsonElement(raw ?: "{}").jsonObject
            val method = req["method"]?.jsonPrimitive?.content ?: throw RpcException("invalid_params", "method gerekli")
            val params = req["params"] as? JsonObject
            val out = withContext(Dispatchers.IO) {
                val core = AgentService.state.value.core
                val lock = AgentService.lock(ctx)
                when (method) {
                    "admin.pairing.start", "admin.pairing.decide" -> lock.require()
                    "admin.devices.revoke" -> lock.requireRevoke(params.string("clientId"))
                }
                if (method.startsWith("lock.")) {
                    lock.local(method, params) { to, what -> core?.lockAlert(to, what) }
                } else if (method.startsWith("netguard.")) {
                    core?.guard?.local(method, params) ?: throw RpcException("unavailable", "Önce uzaktan kontrolü açın")
                } else if (core != null) {
                    core.admin.call(method, params)
                } else {
                    OfflineAdmin(JsonFilePairedStore(AgentService.dataDir(ctx).resolve("paired.json"))).call(method, params)
                }
            }
            result.success(out.toString())
        } catch (e: RpcException) {
            result.error(e.code, e.message, e.data?.toString())
        } catch (e: Exception) {
            result.error("internal", e.message ?: "beklenmeyen hata", null)
        }
    }

    private fun screenSettingsJson(): String {
        val p = AgentPrefs(ctx)
        return buildJsonObject {
            put("keepSharing", JsonPrimitive(p.keepSharingEnabled))
            put("autoConsent", JsonPrimitive(p.autoConsentEnabled))
        }.toString()
    }

    private fun notificationSettingsJson() = buildJsonObject {
        put("enabled", JsonPrimitive(AgentPrefs(ctx).notificationSharing))
        put("actions", JsonPrimitive(AgentPrefs(ctx).notificationActions))
        put("calls", JsonPrimitive(AgentPrefs(ctx).callSharing))
        put("callActions", JsonPrimitive(AgentPrefs(ctx).callActions))
        put("access", JsonPrimitive(RcNotificationListener.accessGranted(ctx)))
    }.toString()

    private fun permissionsJson(p: Permissions): String {
        fun g(b: Boolean) = JsonPrimitive(if (b) "granted" else "denied")
        return buildJsonObject {
            put("accessibility", g(p.accessibility))
            put("allFiles", g(p.allFiles))
            put("notificationPolicy", g(p.notificationPolicy))
            put("batteryOptimization", g(p.batteryOptimization))
            put("notifications", g(p.notifications))
        }.toString()
    }

    /** İlgili Ayarlar ekranını açar ya da çalışma zamanı iznini ister. */
    private fun openPermission(name: String): Boolean {
        val pkg = Uri.parse("package:${ctx.packageName}")
        val intent = when (name) {
            "accessibility" -> Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
            "allFiles" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, pkg)
                } else {
                    activity.requestPermissions(
                        arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE), REQUEST_CODE,
                    )
                    return true
                }
            "notificationPolicy" -> Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
            "batteryOptimization" -> @Suppress("BatteryLife") Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, pkg)
            "notificationAccess" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                        Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, RcNotificationListener.component(ctx).flattenToString(),
                    )
                } else {
                    Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                }
            "notifications" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE)
                    return true
                } else {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
                }
            "netguard" -> return runCatching {
                activity.startActivity(Intent(BinderGuardEngine.SETUP).setPackage(BinderGuardEngine.PACKAGE))
            }.isSuccess
            else -> return false
        }
        return runCatching { activity.startActivity(intent) }
            .recoverCatching { activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkg)) }
            .isSuccess
    }

    companion object {
        const val METHODS = "io.rcontrol.mobile/agent"
        const val EVENTS = "io.rcontrol.mobile/agent/events"
        private const val REQUEST_CODE = 4780

        /** Ayar kilidi varken yönetenin izni gereken değişiklikler. */
        private val LOCKED = setOf(
            "agent.setEnabled", "agent.setScreenSettings", "agent.setClipboardAllowed", "agent.setFindAllowed",
            "agent.setNotificationSharing", "agent.setNotificationActions", "agent.setCallSharing", "agent.setCallActions",
            "agent.setNotificationMuted", "guard.uninstall",
        )
    }
}
