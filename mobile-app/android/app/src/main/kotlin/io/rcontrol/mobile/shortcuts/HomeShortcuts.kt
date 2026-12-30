package io.rcontrol.mobile.shortcuts

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import android.widget.Toast
import io.rcontrol.agent.quick.QuickAction
import io.rcontrol.agent.quick.QuickClient
import io.rcontrol.agent.quick.QuickResult
import io.rcontrol.agent.quick.QuickStore
import io.rcontrol.mobile.KeystoreSealer
import io.rcontrol.mobile.MainActivity
import io.rcontrol.mobile.R
import io.rcontrol.mobile.agent.AgentService
import io.rcontrol.mobile.localized
import io.rcontrol.mobile.openBluetoothBridge
import java.util.Date
import kotlin.concurrent.thread

/**
 * Ana ekran aracı ile hızlı ayar düğmelerinin ortak işi (ADR-0058): seçili bilgisayara tek istek
 * gönderir ve sonucu gösterir. Flutter başlatılmaz. Yalnız ana iş parçacığından kullanılır.
 */
object HomeShortcuts {
    /** Uygulamanın açacağı sayfa ([MainActivity] Intent eylemi). */
    const val OPEN_INPUT = "io.rcontrol.mobile.OPEN_INPUT"
    const val OPEN_SETTINGS = "io.rcontrol.mobile.OPEN_SHORTCUT_SETTINGS"

    /** Son işin durumu; [at] null: sürüyor. */
    class Status(val action: QuickAction, val text: String, val at: Date?)

    var status: Status? = null
        private set
    private val busy = mutableSetOf<QuickAction>()
    private val main = Handler(Looper.getMainLooper())

    /** Hızlı ayarlar açıkken görünen düğmeler. */
    internal val tiles = mutableSetOf<ShortcutTile>()

    @Volatile
    private var store: QuickStore? = null

    fun store(ctx: Context): QuickStore = store ?: synchronized(this) {
        store ?: QuickStore(ctx.applicationContext.noBackupFilesDir.resolve("home-shortcuts.bin"), KeystoreSealer).also { store = it }
    }

    /** Uygulamayı [page] sayfasında açar. */
    fun open(ctx: Context, page: String): PendingIntent = PendingIntent.getActivity(ctx, 0, openIntent(ctx, page), FLAGS)

    internal fun openIntent(ctx: Context, page: String): Intent = Intent(ctx, MainActivity::class.java).setAction(page)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    /** Hızlı ayar düğmesinden: servis başlatılamazsa iş bu süreçte yapılır. */
    fun start(ctx: Context, action: QuickAction) {
        try {
            ctx.startForegroundService(ShortcutService.intent(ctx, action))
        } catch (e: IllegalStateException) { // arka plandan başlatmaya izin yok
            Log.w("Shortcuts", "servis başlatılamadı", e)
            run(ctx.applicationContext, action) {}
        }
    }

    /** Aynı iş sürerken yenisi başlamaz. */
    internal fun run(app: Context, action: QuickAction, done: () -> Unit) {
        val function = when (action) {
            QuickAction.LOCK -> "power"
            QuickAction.MUTE -> "audio"
            QuickAction.CHILD -> null
        }
        if (function != null && AgentService.lock(app).closed(function)) {
            Toast.makeText(app, app.localized(R.string.function_locked), Toast.LENGTH_SHORT).show()
            return done()
        }
        if (!busy.add(action)) return done()
        show(app, Status(action, app.localized(R.string.shortcut_busy), null))
        thread(name = "home-shortcut") {
            val text = try {
                val target = store(app).target()
                if (target == null) {
                    R.string.shortcut_choose
                } else {
                    val version = app.packageManager.getPackageInfo(app.packageName, 0).versionName.orEmpty()
                    message(QuickClient(target, version, tunnel = { openBluetoothBridge(app, it) }).run(action))
                }
            } catch (e: Exception) {
                Log.w("Shortcuts", "yapılamadı", e)
                R.string.shortcut_failed
            }
            main.post {
                busy.remove(action)
                val s = app.localized(text)
                show(app, Status(action, s, Date()))
                Toast.makeText(app, s, Toast.LENGTH_SHORT).show()
                done()
            }
        }
    }

    internal fun message(r: QuickResult) = when (r) {
        QuickResult.LOCKED -> R.string.shortcut_locked
        QuickResult.MUTED -> R.string.shortcut_muted
        QuickResult.UNMUTED -> R.string.shortcut_unmuted
        QuickResult.CHILD -> R.string.shortcut_child
        QuickResult.ALREADY_GIVEN -> R.string.shortcut_already_given
        QuickResult.CHOOSE -> R.string.give_who // GiveActivity sorar, buraya düşmez
        QuickResult.NO_CHILD_MODE -> R.string.shortcut_no_child_mode
        QuickResult.UNREACHABLE -> R.string.shortcut_unreachable
        QuickResult.NO_ANSWER -> R.string.shortcut_no_answer
        QuickResult.UNPAIRED -> R.string.shortcut_unpaired
        QuickResult.WRONG_IDENTITY -> R.string.shortcut_wrong_identity
        QuickResult.NO_SESSION -> R.string.shortcut_no_session
        QuickResult.FAILED -> R.string.shortcut_failed
    }

    internal fun show(ctx: Context, s: Status) {
        status = s
        refresh(ctx)
    }

    /** Seçili bilgisayar değişti: önceki bilgisayarın sonucu görünmesin. */
    fun targetChanged(ctx: Context) {
        status = null
        refresh(ctx)
    }

    private fun refresh(ctx: Context) {
        ShortcutWidget.refresh(ctx)
        tiles.forEach { it.refresh() }
    }

    internal const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
}

/** Tek istek süresince yaşar: pil tasarrufunda arka planın ağı kapalıdır, ön plan servisinin açık. */
class ShortcutService : Service() {
    private var left = 0

    /** Yalnız bununla durulur: sırada bekleyen yeni başlatma varsa sistem servisi ayakta tutar. */
    private var last = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        last = startId
        try {
            startForeground(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } catch (e: IllegalStateException) {
            Log.w("Shortcuts", "ön plana geçilemedi", e)
        }
        val action = QuickAction.entries.firstOrNull { it.name == intent?.action }
        val locked = intent?.getBooleanExtra(EXTRA_WIDGET, false) == true &&
            getSystemService(KeyguardManager::class.java).isDeviceLocked
        if (locked) Toast.makeText(this, localized(R.string.shortcut_unlock_phone), Toast.LENGTH_SHORT).show()
        if (action == null || locked) {
            if (left == 0) stopSelf(last)
            return START_NOT_STICKY
        }
        left++
        HomeShortcuts.run(applicationContext, action) { if (--left == 0) stopSelf(last) }
        return START_NOT_STICKY
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, localized(R.string.shortcut_label), NotificationManager.IMPORTANCE_LOW),
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_agent)
            .setContentTitle(localized(R.string.shortcut_busy))
            .build()
    }

    companion object {
        private const val CHANNEL = "home_shortcuts"
        private const val NOTIFICATION_ID = 47807
        private const val EXTRA_WIDGET = "widget"

        fun intent(ctx: Context, action: QuickAction): Intent = Intent(ctx, ShortcutService::class.java).setAction(action.name)

        /** Ana ekran aracının düğmesi: telefon kilitliyse iş yapılmaz. */
        fun fromWidget(ctx: Context, action: QuickAction): PendingIntent = PendingIntent.getForegroundService(
            ctx, 0, intent(ctx, action).putExtra(EXTRA_WIDGET, true), HomeShortcuts.FLAGS,
        )
    }
}
