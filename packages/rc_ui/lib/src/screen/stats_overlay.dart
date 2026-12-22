import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import 'screen_peer.dart';

/// "30 fps · 42 ms" (gecikme: ağ + tampon + çözme; yakalama ve kodlama dahil değil).
class StatsOverlay extends StatelessWidget {
  const StatsOverlay({
    super.key,
    required this.stats,
    this.color = Colors.white,
  });
  final Color color;
  final ScreenStats? stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s == null) return const SizedBox.shrink();
    return Text(
      RcLocalizations.of(context).screenStats(s.fps, s.latencyMs),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
