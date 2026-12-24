package io.rcontrol.mobile.agent

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import io.rcontrol.agent.device.GlobalAction

/**
 * Erişilebilirlik hizmeti: sistem eylemleri (ADR-0025), PC'den dokunma ve yazma ile ekran kaydı
 * onayının dar pencerede otomatik verilmesi (ADR-0030 §9, ADR-0031) ve çocuk modu (ADR-0090). Yalnız pencere durum
 * olaylarını alır; pencere içeriğini kaydetmez, günlüğe yazmaz.
 */
class RcAccessibilityService : AccessibilityService() {
    private var child: io.rcontrol.mobile.child.ChildModeHost? = null

    override fun onServiceConnected() {
        instance = this
        child?.close()
        child = io.rcontrol.mobile.child.ChildModeHost(this)
        PermissionWatcher.notifyChanged()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        child?.close()
        child = null
        instance = null
        PermissionWatcher.notifyChanged()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        child?.close()
        child = null
        instance = null
        PermissionWatcher.notifyChanged()
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        io.rcontrol.mobile.screen.ConsentClicker.onEvent(this, event)
        child?.onEvent(event)
    }
    override fun onInterrupt() = Unit

    companion object {
        @Volatile
        private var instance: RcAccessibilityService? = null

        val connected: Boolean get() = instance != null

        /** Bağlı hizmet (dokunma ve yazma için); bağlı değilse null. */
        val service: RcAccessibilityService? get() = instance

        /** Hizmet bağlı değilse null. */
        val childMode: io.rcontrol.mobile.child.ChildModeHost? get() = instance?.child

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
