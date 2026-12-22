package io.rcontrol.mobile.backup

import android.app.Activity
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.backup.BackupItem
import io.rcontrol.agent.backup.BackupProgress
import io.rcontrol.agent.backup.BackupTarget
import io.rcontrol.mobile.backup.PhotoBackupService.Center
import java.util.concurrent.Executors

/** Dart `backupTargetJson`. */
internal fun target(m: Map<String, Any?>) = BackupTarget(
    deviceId = m["deviceId"] as String,
    hosts = (m["hosts"] as List<*>).map { h -> (h as Map<*, *>).let { it["host"] as String to (it["port"] as Number).toInt() } },
    fingerprint = m["fingerprint"] as String,
    token = m["token"] as String,
    folder = m["folder"] as String,
)

/** Dart `BackupStatus.fromEvent`. */
internal fun BackupProgress.toMap(deviceId: String?) = mapOf(
    "deviceId" to deviceId, "total" to total, "done" to done, "failed" to failed,
    "name" to name, "fraction" to fraction, "finished" to finished, "error" to error,
)

/** Fotoğraf yedeklemenin Flutter tarafı (rc_ui `PhotoBackup`, ADR-0049). */
class PhotoBackupChannel(private val activity: Activity) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val ctx = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newFixedThreadPool(3)
    private val library = PhotoLibrary(ctx)
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null
    private var permission: MethodChannel.Result? = null

    /** Son okunan liste; sayfalar bundan verilir. */
    @Volatile
    private var photos: List<BackupItem> = emptyList()

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/progress").also { it.setStreamHandler(this) }
    }

    fun dispose() {
        onCancel(null)
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
        permission = null
        work.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "allowed" -> result.success(library.allowed())
            "ask" -> {
                permission?.success(library.allowed())
                permission = result
                activity.requestPermissions(PhotoLibrary.permissions(call.argument<Boolean>("videos")!!), REQUEST)
            }
            "scan" -> later(result) {
                val device = call.argument<String>("deviceId")!!
                val db = BackupDb.get(ctx)
                val done = db.keys(device)
                val all = library.items(call.argument<Boolean>("videos")!!)
                photos = all
                mapOf("total" to all.size, "missing" to all.count { it.key !in done }, "pending" to db.pending(device).size)
            }
            "page" -> later(result) {
                val done = BackupDb.get(ctx).keys(call.argument<String>("deviceId")!!)
                photos.drop(call.argument<Int>("offset")!!).take(call.argument<Int>("limit")!!).map {
                    mapOf("id" to it.id, "name" to it.name, "size" to it.size, "taken" to it.taken, "done" to (it.key in done), "video" to it.video)
                }
            }
            "thumbnail" -> later(result) { library.thumbnail(call.argument<Number>("id")!!.toLong(), call.argument<Boolean>("video")!!) }
            "history" -> later(result) { BackupDb.get(ctx).history(call.argument<String>("deviceId")!!, 500) }
            "start" -> {
                val ids = call.argument<List<Number>>("ids")?.map { it.toLong() }?.toSet()
                result.success(Center.start(ctx, Center.Request(target(call.arguments()!!), ids, call.argument<Boolean>("videos")!!, call.argument<Boolean>("resume")!!)))
            }
            "auto" -> later(result) { AutoBackup.state(ctx, call.argument<String>("deviceId")!!) }
            "autoSet" -> later(result) {
                AutoBackup.set(
                    ctx, target(call.arguments()!!), call.argument<Boolean>("allFolders")!!, call.argument<Boolean>("videos")!!,
                )
            }
            "autoOff" -> later(result) { AutoBackup.off(ctx, call.argument<String>("deviceId")!!) }
            "autoSync" -> later(result) { AutoBackup.sync(ctx, call.argument<List<Map<String, Any?>>>("agents")!!.map(::target)) }
            "cancel" -> {
                Center.cancel()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(code: Int) {
        if (code != REQUEST) return
        permission?.success(library.allowed())
        permission = null
    }

    private fun later(result: MethodChannel.Result, block: () -> Any?) = work.execute {
        val r = runCatching(block)
        main.post {
            // Unit platform kanalından geçmez.
            r.onSuccess { result.success(if (it is Unit) null else it) }.onFailure {
                Log.w("PhotoBackup", "okunamadı", it)
                result.error("failed", null, null)
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val send = {
            val p = Center.progress
            events.success(p?.toMap(Center.deviceId))
        }
        Center.onChange = send
        send()
    }

    override fun onCancel(arguments: Any?) {
        Center.onChange = null
    }

    private companion object {
        const val NAME = "rc/photoBackup"
        const val REQUEST = 47803
    }
}
