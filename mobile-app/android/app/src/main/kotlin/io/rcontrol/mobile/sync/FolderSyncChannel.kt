package io.rcontrol.mobile.sync

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.agent.sync.SyncEntry
import io.rcontrol.agent.sync.SyncProgress
import io.rcontrol.mobile.agent.PermissionWatcher
import io.rcontrol.mobile.backup.target
import java.io.File
import java.util.concurrent.Executors

/** Klasör eşitlemenin Flutter tarafı (rc_ui `FolderSync`, ADR-0095). */
class FolderSyncChannel(private val activity: Activity) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val ctx = activity.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private var methods: MethodChannel? = null
    private var events: EventChannel? = null
    private var picking: MethodChannel.Result? = null
    private val tick = object : Runnable {
        override fun run() {
            FolderSync.runAutoInBackground(ctx)
            main.postDelayed(this, 60_000)
        }
    }

    fun register(messenger: BinaryMessenger) {
        methods = MethodChannel(messenger, NAME).also { it.setMethodCallHandler(this) }
        events = EventChannel(messenger, "$NAME/progress").also { it.setStreamHandler(this) }
    }

    fun dispose() {
        onStop()
        onCancel(null)
        methods?.setMethodCallHandler(null)
        events?.setStreamHandler(null)
        picking = null
        work.shutdown()
    }

    /** Uygulama önplandayken dakikada bir bakılır; arka planda sistemin zamanlayıcısı çalışır. */
    fun onStart() {
        main.removeCallbacks(tick)
        main.postDelayed(tick, 5_000)
    }

    fun onStop() = main.removeCallbacks(tick)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        fun id() = call.argument<String>("id")!!
        when (call.method) {
            "allowed" -> result.success(PermissionWatcher.allFilesGranted(ctx))
            "ask" -> result.success(ask())
            "pick" -> pick(result)
            "list" -> later(result) {
                FolderSync.store(ctx).list().filter { it.target.deviceId == call.argument<String>("deviceId") }.map { it.toMap() }
            }
            "add" -> later(result) { FolderSync.add(ctx, target(call.arguments()!!), call.argument<String>("local")!!) }
            "remove" -> later(result) { FolderSync.remove(ctx, id()) }
            "auto" -> later(result) { FolderSync.setAuto(ctx, id(), call.argument<Boolean>("on")!!) }
            "run" -> later(result) {
                if (call.argument<Boolean>("restore")!!) FolderSync.forget(ctx, id())
                FolderSyncService.start(ctx, id(), call.argument<Boolean>("mass")!!)
            }
            "cancel" -> {
                FolderSync.cancel()
                result.success(null)
            }
            "sync" -> later(result) { FolderSync.sync(ctx, call.argument<List<Map<String, Any?>>>("agents")!!.map(::target)) }
            else -> result.notImplemented()
        }
    }

    private fun ask(): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.startActivity(
                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:${ctx.packageName}")),
            )
        } else {
            activity.requestPermissions(
                arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE), REQUEST,
            )
        }
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** Sistemin klasör seçicisi; yeni klasör de orada açılır. */
    private fun pick(result: MethodChannel.Result) {
        picking?.success(null)
        picking = result
        try {
            @Suppress("DEPRECATION") // FlutterActivity ComponentActivity değildir
            activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQUEST)
        } catch (_: ActivityNotFoundException) {
            picking = null
            result.error("failed", null, null)
        }
    }

    fun onActivityResult(code: Int, resultCode: Int, data: Intent?) {
        if (code != REQUEST) return
        val r = picking ?: return
        picking = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return r.success(null)
        val path = pathOf(uri)
        // Bulut klasörünün diskte yolu yoktur.
        if (path == null || !File(path).isDirectory) r.error("unsupported", null, null) else r.success(path)
    }

    private fun pathOf(tree: Uri): String? {
        if (tree.authority != "com.android.externalstorage.documents") return null
        val (volume, rel) = DocumentsContract.getTreeDocumentId(tree).split(':', limit = 2).takeIf { it.size == 2 } ?: return null
        @Suppress("DEPRECATION")
        val root = if (volume == "primary") Environment.getExternalStorageDirectory() else File("/storage/$volume")
        return File(root, rel).path
    }

    private fun later(result: MethodChannel.Result, block: () -> Any?) = work.execute {
        val r = runCatching(block)
        main.post {
            r.onSuccess { result.success(if (it is Unit) null else it) }.onFailure {
                Log.w("FolderSync", "olmadı", it)
                result.error("failed", null, null)
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val send = { events.success(FolderSync.progress?.let { (id, p) -> p.toMap(id) }) }
        FolderSync.onChange = send
        send()
    }

    override fun onCancel(arguments: Any?) {
        FolderSync.onChange = null
    }

    private companion object {
        const val NAME = "rc/folderSync"
        const val REQUEST = 47807
    }
}

private fun SyncEntry.toMap() = mapOf(
    "id" to id, "local" to local, "remote" to target.folder, "auto" to (home != null), "lastAt" to lastAt, "sent" to sent,
    "received" to received, "trashed" to trashed, "conflicts" to conflicts, "failed" to failed, "skipped" to skipped,
    "error" to lastError, "ask" to ask,
)

private fun SyncProgress.toMap(id: String) = mapOf(
    "id" to id, "total" to total, "done" to done, "name" to name, "fraction" to fraction, "finished" to finished,
)
