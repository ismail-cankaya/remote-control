package io.rcontrol.mobile.agent

import android.content.Context
import io.digitalbalance.phone.ChildModeApp
import io.digitalbalance.phone.ChildModeHost
import io.digitalbalance.phone.PasswordCheck
import io.rcontrol.agent.netguard.GuardVault
import io.rcontrol.agent.netguard.PasswordResult
import io.rcontrol.mobile.AppLanguage
import java.io.File

/**
 * Dijital dengenin çocuk moduna uygulamanın verdikleri (ADR-0099): veri klasörü, erişilebilirlik
 * hizmeti, parola kasası ve dil. Manifestteki `io.digitalbalance.phone.APP` bu sınıfı gösterir.
 */
class RcChildMode : ChildModeApp {
    @Volatile private var vault: GuardVault? = null

    override fun dir(ctx: Context): File = AgentService.dataDir(ctx).toFile().also { it.mkdirs() }

    override val host: ChildModeHost? get() = RcAccessibilityService.childMode
    override val connected: Boolean get() = RcAccessibilityService.connected

    override fun resources(ctx: Context): Context = AppLanguage.resources(ctx)

    /** Dosya adı 5.9.0'dan beri aynıdır: eski parola geçerli kalır. */
    private fun vault(ctx: Context): GuardVault =
        vault ?: synchronized(this) { vault ?: GuardVault(dir(ctx), name = "child-password").also { vault = it } }

    override fun passwordSet(ctx: Context): Boolean = vault(ctx).passwordSet

    override fun setPassword(ctx: Context, password: String) = vault(ctx).setPassword(password)

    override fun check(ctx: Context, password: String): PasswordCheck = when (val r = vault(ctx).check(WHO, password)) {
        PasswordResult.Ok -> PasswordCheck.Ok
        is PasswordResult.Wrong -> PasswordCheck.Wrong(r.remaining)
        is PasswordResult.Locked -> PasswordCheck.Locked(r.retryAfterSeconds)
    }

    private companion object {
        /** Parola denemelerinin adı: denemeler hep telefonun başındadır. */
        const val WHO = "phone"
    }
}
