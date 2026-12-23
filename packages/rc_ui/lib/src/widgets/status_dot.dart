import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';

String presenceLabel(RcLocalizations l, Presence p) => switch (p) {
  // Telefonda ağ Wi-Fi'dir; bilgisayarda kablo da olabilir.
  Presence.connected when _phone => l.presenceWifiConnected,
  Presence.onNetwork when _phone => l.presenceWifi,
  Presence.connected => l.presenceConnected,
  Presence.bluetoothConnected => l.presenceBluetoothConnected,
  Presence.onNetwork => l.presenceOnNetwork,
  Presence.notSeen => l.presenceNotSeen,
  Presence.unknown => l.presenceUnknown,
  Presence.searching => l.presenceSearching,
  Presence.unreachable => l.presenceUnreachable,
  Presence.bluetoothPaired => l.presenceBluetoothPaired,
};

bool get _phone => defaultTargetPlatform == TargetPlatform.android;

/// Ağ durumu: dolu ya da boş nokta ile yazısı. Durum yalnız renkle anlatılmaz; yazıya yer
/// yoksa ([compact]) yazı ipucu ve ekran okuyucu etiketi olur.
class StatusDot extends StatelessWidget {
  const StatusDot(
    this.presence, {
    super.key,
    this.compact = false,
    this.detail,
  });
  final Presence presence;
  final bool compact;

  /// Durumdan sonra yazılan ek bilgi (ör. işletim sistemi, adres).
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final label = presenceLabel(RcLocalizations.of(context), presence);
    final on = presence.online;
    final dot = Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? c.online : null,
        border: on ? null : Border.all(color: c.muted, width: 2),
      ),
    );
    if (compact) {
      return Tooltip(message: label, child: dot);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            detail == null ? label : '$label · $detail',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.muted),
          ),
        ),
      ],
    );
  }
}
