package io.rcontrol.mobile.agent

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Telefon açılınca veya uygulama güncellenince, kullanıcı ajanı açık bıraktıysa yeniden başlatır. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                if (AgentPrefs(ctx).enabled) AgentService.start(ctx)
        }
    }
}
