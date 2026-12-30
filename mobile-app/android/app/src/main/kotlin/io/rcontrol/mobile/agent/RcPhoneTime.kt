package io.rcontrol.mobile.agent

import android.content.Context
import io.digitalbalance.phone.PhoneLimitRemote
import io.rcontrol.agent.device.PhoneTimePort

/** Dijital dengenin telefondaki günlük süresi (ADR-0111). */
class RcPhoneTime(private val ctx: Context) : PhoneTimePort {
    override val allowed get() = PhoneLimitRemote.allowed(ctx)
    override fun view() = PhoneLimitRemote.view(ctx)
    override fun set(days: List<Int>, from: Int, to: Int, apps: Set<String>) = PhoneLimitRemote.set(ctx, days, from, to, apps)
    override fun give(minutes: Int) = PhoneLimitRemote.give(ctx, minutes)
    override fun free(on: Boolean) = PhoneLimitRemote.free(ctx, on)

    /** Ayarlar açılırsa erişilebilirlik kapatılabilir. */
    override fun apps() = PhoneNotifications.apps(ctx).filter { it.packageName != "com.android.settings" }.map { it.packageName to it.label }
}
