package io.rcontrol.mobile

import android.content.Context
import android.content.res.Configuration
import androidx.annotation.StringRes
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.rcontrol.mobile.shortcuts.ShortcutTile
import io.rcontrol.mobile.shortcuts.ShortcutWidget
import java.util.Locale

/**
 * Uygulamanın dili (ADR-0093): telefonun dilinden bağımsız, varsayılan Türkçe. Arayüzden `rc/language`
 * kanalıyla gelir ve uygulama kapalıyken çıkan bildirimler için saklanır.
 */
object AppLanguage {
    private const val KEY = "language"
    private val codes = setOf("tr", "en")

    @Volatile private var code: String? = null
    @Volatile private var context: Context? = null

    private fun prefs(ctx: Context) = ctx.applicationContext.getSharedPreferences("rc_language", Context.MODE_PRIVATE)

    fun of(ctx: Context): String =
        code ?: (prefs(ctx).getString(KEY, null)?.takeIf { it in codes } ?: "tr").also { code = it }

    fun set(ctx: Context, value: String) {
        if (value !in codes || value == of(ctx)) return
        prefs(ctx).edit().putString(KEY, value).apply()
        code = value
        context = null
        ShortcutWidget.refresh(ctx.applicationContext)
        ShortcutTile.refreshAll()
    }

    /** Kaynakları seçili dilde veren bağlam; pencere ya da hizmet için kullanılmaz. */
    internal fun resources(ctx: Context): Context = context ?: ctx.applicationContext.let { app ->
        val config = Configuration(app.resources.configuration).apply { setLocale(Locale.forLanguageTag(of(ctx))) }
        app.createConfigurationContext(config)
    }.also { context = it }

    fun register(messenger: BinaryMessenger, ctx: Context) {
        MethodChannel(messenger, "rc/language").setMethodCallHandler { call, result ->
            if (call.method == "set") {
                set(ctx, call.arguments as? String ?: "")
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }
}

/** Uygulamanın dilindeki metin; `getString` telefonun dilini kullanırdı. */
fun Context.localized(@StringRes id: Int, vararg args: Any): String =
    AppLanguage.resources(this).getString(id, *args)
