import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../theme/rc_colors.dart';
import 'input/touch_to_pc.dart';
import 'recording_badge.dart';
import 'screen_session.dart';
import 'stats_overlay.dart';

class ScreenTopBar extends StatelessWidget {
  const ScreenTopBar({
    super.key,
    required this.st,
    required this.monitors,
    required this.touchMode,
    this.showTouchMode = true,
    required this.onMode,
    required this.onKeyboard,
    required this.onMonitor,
    required this.onQuality,
    required this.onStop,
    required this.fullscreen,
    required this.onFullscreen,
    this.pc = false,
    this.viewOnly = false,
    this.captured = false,
    this.onCapture,
    this.onLock,
    this.onSas,
    this.showStats = true,
    this.keysBar,
    this.onKeysBar,
    this.apps = false,
    this.onApps,
    this.chat = false,
    this.unread = 0,
    this.onChat,
    this.call = false,
    this.onCall,
    this.onRecord,
    this.zoom = false,
    this.onZoom,
  });

  /// Yakınlaştırma düğmeleri açık mı; [onZoom] null: bu görünümde yakınlaştırma yok.
  final bool zoom;
  final VoidCallback? onZoom;

  /// Kaydı başlatır ya da durdurur; null: bu cihaz kaydedilemez.
  final VoidCallback? onRecord;

  /// Görüşme paneli açık mı; [onCall] null: hedefte görüşme yok.
  final bool call;
  final VoidCallback? onCall;

  /// Mesajlar paneli açık mı; [onChat] null: hedefte mesajlaşma yok.
  final bool chat;
  final int unread;
  final VoidCallback? onChat;

  /// Uygulamalar paneli açık mı; [onApps] null: hedefte uygulama listesi yok.
  final bool apps;
  final VoidCallback? onApps;

  /// Kare hızı ve gecikme yazısı.
  final bool showStats;

  /// Kısayol tuşları çubuğu görünüyor mu; null: bu hedefte çubuk yok.
  final bool? keysBar;
  final VoidCallback? onKeysBar;

  /// Masaüstünden Windows PC kontrolü: dokunmatik ve yazılım klavyesi düğmeleri yerine
  /// yakalama, kilitleme ve Ctrl+Alt+Del.
  final bool pc;

  /// Misafir: giriş düğmeleri yoktur (ADR-0097).
  final bool viewOnly;
  final bool captured;
  final VoidCallback? onCapture;
  final VoidCallback? onLock;
  final VoidCallback? onSas;
  final bool fullscreen;
  final VoidCallback onFullscreen;
  final ScreenViewState st;
  final List<MonitorInfo> monitors;
  final TouchMode touchMode;
  final bool showTouchMode;
  final ValueChanged<TouchMode> onMode;
  final VoidCallback onKeyboard;
  final ValueChanged<int> onMonitor;
  final ValueChanged<ScreenQuality> onQuality;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    return Material(
      color: c.hero,
      child: IconTheme(
        data: IconThemeData(color: c.onHero),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Başta ve yazılı: dar ekranda kaydırmadan görünsün, menünün X'iyle karışmasın.
              if (fullscreen)
                TextButton.icon(
                  onPressed: onFullscreen,
                  icon: Icon(Icons.fullscreen_exit, color: c.onHero),
                  label: Text(
                    l10n.screenExitFullscreen,
                    style: TextStyle(color: c.onHero),
                  ),
                ),
              if (monitors.length > 1)
                PopupMenuButton<int>(
                  tooltip: l10n.screenMonitor,
                  icon: const Icon(Icons.monitor),
                  onSelected: onMonitor,
                  itemBuilder: (_) => [
                    for (final m in monitors)
                      CheckedPopupMenuItem(
                        value: m.index,
                        checked: m.index == st.monitor,
                        child: Text(
                          l10n.screenMonitorLabel(
                            m.index + 1,
                            m.width,
                            m.height,
                          ),
                        ),
                      ),
                  ],
                ),
              PopupMenuButton<ScreenQuality>(
                tooltip: l10n.screenQuality,
                icon: const Icon(Icons.high_quality),
                onSelected: onQuality,
                itemBuilder: (_) => [
                  for (final q in ScreenQuality.values)
                    CheckedPopupMenuItem(
                      value: q,
                      checked: q == st.quality,
                      child: Text(qualityLabel(l10n, q)),
                    ),
                ],
              ),
              if (viewOnly)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    l10n.screenViewOnly,
                    style: TextStyle(color: c.onHero),
                  ),
                ),
              if (showTouchMode && !pc && !viewOnly)
                IconButton(
                  tooltip: touchMode == TouchMode.direct
                      ? l10n.screenModeDirect
                      : l10n.screenModeTouchpad,
                  icon: Icon(
                    touchMode == TouchMode.direct
                        ? Icons.touch_app
                        : Icons.mouse,
                  ),
                  onPressed: () => onMode(
                    touchMode == TouchMode.direct
                        ? TouchMode.touchpad
                        : TouchMode.direct,
                  ),
                ),
              if (onZoom != null)
                IconButton(
                  tooltip: zoom ? l10n.screenZoomHide : l10n.screenZoom,
                  isSelected: zoom,
                  icon: Icon(
                    Icons.zoom_in,
                    color: zoom ? c.onHeroButton : c.onHero,
                  ),
                  style: zoom
                      ? IconButton.styleFrom(backgroundColor: c.heroButton)
                      : null,
                  onPressed: onZoom,
                ),
              if (viewOnly)
                const SizedBox.shrink()
              else if (pc) ...[
                IconButton(
                  tooltip: captured
                      ? l10n.screenCaptureStop
                      : l10n.screenCaptureStart,
                  isSelected: captured,
                  icon: Icon(
                    captured ? Icons.keyboard : Icons.keyboard_outlined,
                  ),
                  // Açık durumu simge, zemin ve yanındaki yazı birlikte anlatır.
                  style: captured
                      ? IconButton.styleFrom(
                          backgroundColor: c.heroButton,
                          foregroundColor: c.onHeroButton,
                        )
                      : null,
                  onPressed: onCapture,
                ),
                if (captured)
                  Text(
                    l10n.screenCaptureHint,
                    style: TextStyle(color: c.onHero),
                  ),
                IconButton(
                  tooltip: l10n.screenLockPc,
                  icon: const Icon(Icons.lock_outline),
                  onPressed: onLock,
                ),
                IconButton(
                  tooltip: l10n.screenSendSas,
                  icon: const Icon(Icons.security),
                  onPressed: onSas,
                ),
              ] else
                IconButton(
                  tooltip: l10n.screenKeyboard,
                  icon: const Icon(Icons.keyboard),
                  onPressed: onKeyboard,
                ),
              if (keysBar case final shown?)
                IconButton(
                  tooltip: shown ? l10n.screenKeysHide : l10n.screenKeysShow,
                  isSelected: shown,
                  icon: Icon(
                    shown ? Icons.keyboard_alt : Icons.keyboard_alt_outlined,
                    color: c.onHero,
                  ),
                  onPressed: onKeysBar,
                ),
              if (onApps != null)
                IconButton(
                  tooltip: apps ? l10n.screenAppsHide : l10n.sectionApps,
                  isSelected: apps,
                  icon: Icon(
                    Icons.apps,
                    color: apps ? c.onHeroButton : c.onHero,
                  ),
                  style: apps
                      ? IconButton.styleFrom(backgroundColor: c.heroButton)
                      : null,
                  onPressed: onApps,
                ),
              if (onChat != null)
                IconButton(
                  tooltip: chat
                      ? l10n.messagesHide
                      : unread > 0
                      ? '${l10n.sectionMessages}: ${l10n.messagesUnread(unread)}'
                      : l10n.sectionMessages,
                  isSelected: chat,
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    label: Text(unread > 99 ? '99+' : '$unread'),
                    child: Icon(
                      Icons.chat_outlined,
                      color: chat ? c.onHeroButton : c.onHero,
                    ),
                  ),
                  style: chat
                      ? IconButton.styleFrom(backgroundColor: c.heroButton)
                      : null,
                  onPressed: onChat,
                ),
              if (onCall != null)
                IconButton(
                  tooltip: call ? l10n.callHidePanel : l10n.sectionCall,
                  isSelected: call,
                  icon: Icon(
                    Icons.call,
                    color: call ? c.onHeroButton : c.onHero,
                  ),
                  style: call
                      ? IconButton.styleFrom(backgroundColor: c.heroButton)
                      : null,
                  onPressed: onCall,
                ),
              if (onRecord case final record?)
                if (st.recordingSince case final since?)
                  RecordingBadge(since: since, onStop: record)
                else
                  IconButton(
                    tooltip: l10n.screenRecordStart,
                    icon: const Icon(Icons.fiber_manual_record_outlined),
                    onPressed: record,
                  ),
              if (!fullscreen)
                IconButton(
                  tooltip: l10n.screenFullscreen,
                  icon: const Icon(Icons.fullscreen),
                  onPressed: onFullscreen,
                ),
              if (showStats) StatsOverlay(stats: st.stats, color: c.onHero),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onStop,
                icon: Icon(Icons.stop_circle_outlined, color: c.onHero),
                label: Text(l10n.screenStop, style: TextStyle(color: c.onHero)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String qualityLabel(RcLocalizations l10n, ScreenQuality q) => switch (q) {
  ScreenQuality.low => l10n.screenQualityLow,
  ScreenQuality.medium => l10n.screenQualityMedium,
  ScreenQuality.high => l10n.screenQualityHigh,
};
