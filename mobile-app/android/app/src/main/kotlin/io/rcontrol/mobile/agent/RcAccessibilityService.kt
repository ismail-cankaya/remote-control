package io.rcontrol.mobile.agent

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import io.rcontrol.agent.device.GlobalAction

/**
 * Erişilebilirlik hizmeti: sistem eylemleri (ADR-0025), PC'den dokunma ve yazma ile ekran kaydı
 * onayının dar pencerede otomatik verilmesi (ADR-0030 §9, ADR-0031). Yalnız pencere durum
 * olaylarını alır; pencere içeriğini kaydetmez, günlüğe yazmaz.
 */
class RcAccessibilityService : AccessibilityService() {
    override fun onServiceConnected() {
        instance = this
        PermissionWatcher.notifyChanged()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        instance = null
        PermissionWatcher.notifyChanged()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        instance = null
        PermissionWatcher.notifyChanged()
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event != null) io.rcontrol.mobile.screen.ConsentClicker.onEvent(this, event)
    }
    override fun onInterrupt() = Unit

    companion object {
        @Volatile
        private var instance: RcAccessibilityService? = null

        val connected: Boolean get() = instance != null

        /** Bağlı hizmet (dokunma ve yazma için); bağlı değilse null. */
        val service: RcAccessibilityService? get() = instance

        /** Hizmet bağlı değilse false. */
        fun perform(a: GlobalAction): Boolean {
            val s = instance ?: return false
            return s.performGlobalAction(
                when (a) {
                    GlobalAction.BACK -> GLOBAL_ACTION_BACK
                    GlobalAction.HOME -> GLOBAL_ACTION_HOME
                    GlobalAction.RECENTS -> GLOBAL_ACTION_RECENTS
                    GlobalAction.NOTIFICATIONS -> GLOBAL_ACTION_NOTIFICATIONS
                    GlobalAction.QUICK_SETTINGS -> GLOBAL_ACTION_QUICK_SETTINGS
                    GlobalAction.POWER_DIALOG -> GLOBAL_ACTION_POWER_DIALOG
                    GlobalAction.LOCK_SCREEN -> GLOBAL_ACTION_LOCK_SCREEN
                },
            )
        }
    }
}
