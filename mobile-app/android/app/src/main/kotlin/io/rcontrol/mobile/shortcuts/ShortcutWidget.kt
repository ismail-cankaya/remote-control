package io.rcontrol.mobile.shortcuts

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.text.format.DateFormat
import android.widget.RemoteViews
import io.rcontrol.agent.quick.QuickAction
import io.rcontrol.mobile.R
import io.rcontrol.mobile.localized

/** Ana ekran aracı: kilitle, sesi aç/kapat, fare (ADR-0058). */
class ShortcutWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        manager.updateAppWidget(ids, views(context))

    companion object {
        fun refresh(ctx: Context) {
            val manager = AppWidgetManager.getInstance(ctx) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(ctx, ShortcutWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(ctx))
        }

        private fun views(ctx: Context): RemoteViews {
            val target = HomeShortcuts.store(ctx).target()
            // Sonucun yanında saati de yazar: araç sonradan kendiliğinden yenilenmez.
            val last = HomeShortcuts.status?.let { s ->
                listOfNotNull(s.text, s.at?.let { DateFormat.getTimeFormat(ctx).format(it) }).joinToString(" ")
            }
            val title = if (target == null) ctx.localized(R.string.shortcut_choose) else listOfNotNull(target.name, last).joinToString(" · ")
            return RemoteViews(ctx.packageName, R.layout.shortcut_widget).apply {
                setTextViewText(R.id.shortcut_title, title)
                setTextViewText(R.id.shortcut_lock_text, ctx.localized(R.string.shortcut_lock))
                setTextViewText(R.id.shortcut_mute_text, ctx.localized(R.string.shortcut_mute))
                setTextViewText(R.id.shortcut_mouse_text, ctx.localized(R.string.shortcut_mouse))
                val choose = HomeShortcuts.open(ctx, HomeShortcuts.OPEN_SETTINGS)
                setOnClickPendingIntent(R.id.shortcut_title, choose)
                setOnClickPendingIntent(
                    R.id.shortcut_lock, if (target == null) choose else ShortcutService.fromWidget(ctx, QuickAction.LOCK),
                )
                setOnClickPendingIntent(
                    R.id.shortcut_mute, if (target == null) choose else ShortcutService.fromWidget(ctx, QuickAction.MUTE),
                )
                setOnClickPendingIntent(
                    R.id.shortcut_mouse, if (target == null) choose else HomeShortcuts.open(ctx, HomeShortcuts.OPEN_INPUT),
                )
            }
        }
    }
}
