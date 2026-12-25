import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../theme/rc_colors.dart';

/// Süren kaydın süresi; dokununca kayıt durur (ADR-0096).
class RecordingBadge extends StatefulWidget {
  const RecordingBadge({super.key, required this.since, required this.onStop});
  final DateTime since;
  final VoidCallback onStop;

  @override
  State<RecordingBadge> createState() => _RecordingBadgeState();
}

class _RecordingBadgeState extends State<RecordingBadge> {
  late final Timer _tick = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _tick; // başlat
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now().difference(widget.since);
    String two(int v) => v.toString().padLeft(2, '0');
    final time =
        '${d.inHours > 0 ? '${d.inHours}:' : ''}'
        '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    final c = RcColors.of(context);
    return Tooltip(
      message: RcLocalizations.of(context).screenRecordStop,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          backgroundColor: c.danger,
          foregroundColor: c.surface,
        ),
        onPressed: widget.onStop,
        icon: const Icon(Icons.stop, size: 18),
        label: Text(
          time,
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ),
    );
  }
}
