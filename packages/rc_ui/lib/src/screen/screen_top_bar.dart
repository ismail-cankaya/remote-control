import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import 'input/touch_to_pc.dart';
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
    this.captured = false,
    this.onCapture,
    this.onLock,
    this.onSas,
  });

  /// Masaüstünden Windows PC kontrolü: dokunmatik ve yazılım klavyesi düğmeleri yerine
  /// yakalama, kilitleme ve Ctrl+Alt+Del.
  final bool pc;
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
    return Material(
      color: Colors.black87,
      child: IconTheme(
        data: const IconThemeData(color: Colors.white),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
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
              if (showTouchMode && !pc)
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
              if (pc) ...[
                IconButton(
                  tooltip: captured
                      ? l10n.screenCaptureStop
                      : l10n.screenCaptureStart,
                  isSelected: captured,
                  icon: Icon(
                    captured ? Icons.keyboard : Icons.keyboard_outlined,
                    color: captured ? Colors.lightGreenAccent : null,
                  ),
                  onPressed: onCapture,
                ),
                if (captured)
                  Text(
                    l10n.screenCaptureHint,
                    style: const TextStyle(color: Colors.white),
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
              IconButton(
                tooltip: fullscreen
                    ? l10n.screenExitFullscreen
                    : l10n.screenFullscreen,
                icon: Icon(
                  fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                ),
                onPressed: onFullscreen,
              ),
              StatsOverlay(stats: st.stats),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onStop,
                icon: const Icon(
                  Icons.stop_circle_outlined,
                  color: Colors.redAccent,
                ),
                label: Text(
                  l10n.screenStop,
                  style: const TextStyle(color: Colors.white),
                ),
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
