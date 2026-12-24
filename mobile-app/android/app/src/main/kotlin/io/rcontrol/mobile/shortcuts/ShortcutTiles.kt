package io.rcontrol.mobile.shortcuts

import android.annotation.SuppressLint
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import io.rcontrol.agent.quick.QuickAction
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized

/** Hızlı ayar düğmesi (ADR-0058); [action] null: fare ekranını açar. */
abstract class ShortcutTile(private val action: QuickAction?) : TileService() {
    override fun onStartListening() {
        HomeShortcuts.tiles += this
        refresh()
    }

    override fun onStopListening() {
        HomeShortcuts.tiles -= this
    }

    override fun onDestroy() {
        HomeShortcuts.tiles -= this
        super.onDestroy()
    }

    override fun onClick() {
        // Telefonu eline alan başkası bilgisayarı yönetemesin.
        if (isLocked) unlockAndRun(::act) else act()
    }

    private fun act() = when {
        HomeShortcuts.store(this).target() == null -> openApp(HomeShortcuts.OPEN_SETTINGS)
        action == null -> openApp(HomeShortcuts.OPEN_INPUT)
        else -> HomeShortcuts.start(this, action)
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun openApp(page: String) {
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(HomeShortcuts.open(this, page))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(HomeShortcuts.openIntent(this, page))
        }
    }

    internal fun refresh() {
        val tile = qsTile ?: return
        val pc = HomeShortcuts.store(this).target()?.name
        val last = HomeShortcuts.status?.takeIf {
            it.action == action && (it.at == null || System.currentTimeMillis() - it.at.time < RESULT_MS)
        }
        tile.state = if (last != null && last.at == null) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.subtitle = if (pc == null) localized(R.string.shortcut_choose) else last?.text ?: pc
        tile.updateTile()
    }

    companion object {
        fun refreshAll() = HomeShortcuts.tiles.toList().forEach { it.refresh() }

        /** Sonuç düğmede bu kadar görünür; sonra bilgisayarın adı döner. */
        private const val RESULT_MS = 30_000L
    }
}

class LockTile : ShortcutTile(QuickAction.LOCK)

class MuteTile : ShortcutTile(QuickAction.MUTE)

class ChildTile : ShortcutTile(QuickAction.CHILD)

class MouseTile : ShortcutTile(null)
