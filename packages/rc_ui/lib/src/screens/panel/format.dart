import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';

/// 1024 tabanlı, Türkçe ondalık virgüllü boyut: `800 B`, `1,2 KB`, `32,0 GB`.
String formatBytes(int bytes) {
  const units = ['KB', 'MB', 'GB', 'TB'];
  if (bytes < 1024) return '$bytes B';
  var v = bytes / 1024;
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(1).replaceAll('.', ',')} ${units[i]}';
}

String formatUptime(RcLocalizations l10n, Duration d) {
  if (d.inDays > 0) return l10n.uptimeDays(d.inDays, d.inHours % 24);
  if (d.inHours > 0) return l10n.uptimeHours(d.inHours, d.inMinutes % 60);
  return l10n.uptimeMinutes(d.inMinutes);
}

String capabilityReason(RcLocalizations l10n, CapabilityState s) =>
    s == CapabilityState.noSession ? l10n.capNoSession : l10n.capUnsupported;
