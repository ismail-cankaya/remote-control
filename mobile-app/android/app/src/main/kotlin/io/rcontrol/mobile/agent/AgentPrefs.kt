package io.rcontrol.mobile.agent

import android.content.Context
import io.rcontrol.agent.screen.ScreenSettings
import java.util.UUID

/**
 * Ajanın kalıcı ayarları: açık mı (açılışta başlatma), kalıcı cihaz kimliği ve ekran paylaşımı
 * ayarları (ADR-0030 §1, ADR-0031; ikisi de varsayılan kapalı) pano ve bildirim paylaşımı. Hepsi yalnız
 * telefondan değişir.
 */
class AgentPrefs(ctx: Context) : ScreenSettings {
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

    /** "Ekran paylaşımını açık tut": yayın bitince projeksiyon beklemede kalır. */
    var keepSharingEnabled: Boolean
        get() = p.getBoolean("keepSharing", false)
        set(v) = p.edit().putBoolean("keepSharing", v).apply()

    /** "Ekran kaydı onayını otomatik ver" (ADR-0031). */
    var autoConsentEnabled: Boolean
        get() = p.getBoolean("autoConsent", false)
        set(v) = p.edit().putBoolean("autoConsent", v).apply()

    /** "Pano paylaşımı" (ADR-0038): kumanda panoya yazabilir; varsayılan açık. */
    var clipboardEnabled: Boolean
        get() = p.getBoolean("clipboard", true)
        set(v) = p.edit().putBoolean("clipboard", v).apply()

    /** "Bildirim paylaşımı" (ADR-0039): bildirimler PC'ye gidebilir; varsayılan kapalı. */
    var notificationSharing: Boolean
        get() = p.getBoolean("notifications", false)
        set(v) = p.edit().putBoolean("notifications", v).apply()

    /** "Bilgisayardan yanıt" (ADR-0051): kumanda bildirime yanıt verebilir; varsayılan kapalı. */
    var notificationActions: Boolean
        get() = p.getBoolean("notificationActions", false)
        set(v) = p.edit().putBoolean("notificationActions", v).apply()

    /** "Telefonumu bul" (ADR-0054): kumanda telefonu çaldırabilir; varsayılan kapalı. */
    var findEnabled: Boolean
        get() = p.getBoolean("find", false)
        set(v) = p.edit().putBoolean("find", v).apply()

    /** "Gelen aramaları paylaş" (ADR-0060): arayan PC'de görünür, zil oradan susar; varsayılan kapalı. */
    var callSharing: Boolean
        get() = p.getBoolean("calls", false)
        set(v) = p.edit().putBoolean("calls", v).apply()

    /** "Bilgisayardan yanıtlama" (ADR-0091): arama PC'den yanıtlanır ya da reddedilir; varsayılan kapalı. */
    var callActions: Boolean
        get() = p.getBoolean("callActions", false)
        set(v) = p.edit().putBoolean("callActions", v).apply()

    /** Bildirimi hiç gönderilmeyen paketler. */
    val mutedNotificationApps: Set<String>
        get() = p.getStringSet("mutedNotifications", null)?.toSet().orEmpty()

    @Synchronized
    fun muteNotifications(packageName: String, muted: Boolean) {
        val s = mutedNotificationApps
        p.edit().putStringSet("mutedNotifications", if (muted) s + packageName else s - packageName).apply()
    }

    override fun keepSharing() = keepSharingEnabled

    /** Otomatik onay yalnız erişilebilirlik hizmeti bağlıyken verilebilir (basacak olan o). */
    override fun autoConsent() = autoConsentEnabled && RcAccessibilityService.connected
}
