package io.rcontrol.mobile.agent

import android.content.Context
import java.util.UUID

/** Ajanın kalıcı ayarları: açık mı (açılışta başlatma) ve kalıcı cihaz kimliği. */
class AgentPrefs(ctx: Context) {
    private val p = ctx.applicationContext.getSharedPreferences("agent", Context.MODE_PRIVATE)

    /** Kullanıcı ajanı açtıysa true; telefon açılınca ve uygulama güncellenince yeniden başlar. */
    var enabled: Boolean
        get() = p.getBoolean("enabled", false)
        set(v) = p.edit().putBoolean("enabled", v).apply()

    /** İlk kullanımda üretilen kalıcı cihaz kimliği (`device.info.deviceId`). */
    val deviceId: String
        @Synchronized get() = p.getString("deviceId", null) ?: UUID.randomUUID().toString().also {
            p.edit().putString("deviceId", it).apply()
        }
}
