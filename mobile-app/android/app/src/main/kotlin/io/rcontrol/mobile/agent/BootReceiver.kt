package io.rcontrol.mobile.agent

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import io.rcontrol.mobile.alerts.PcAlertService

/** Telefon açılınca veya uygulama güncellenince, kullanıcı ajanı açık bıraktıysa yeniden başlatır;
 * bilgisayar uyarıları açıksa dinleyiciyi de. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (AgentPrefs(ctx).enabled) AgentService.start(ctx)
                PcAlertService.refresh(ctx)
            }
        }
    }
}
