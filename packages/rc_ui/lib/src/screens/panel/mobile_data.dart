import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/network_info.dart';
import 'panel_common.dart';

/// Ölçülü ağda aktarım onayı. null: kullanıcı vazgeçti; true: mobil veriye onay verdi; false:
/// sormaya gerek yok (aktarım ağ sonradan değişirse yine bekletilir).
Future<bool?> askMobileData(BuildContext context, WidgetRef ref) async {
  if (!await ref.read(mobileDataAskProvider)()) return false;
  if (!context.mounted) return null;
  final l10n = RcLocalizations.of(context);
  final ok = await confirmDialog(
    context,
    title: l10n.mobileDataTitle,
    body: l10n.mobileDataBody,
    confirmLabel: l10n.mobileDataUse,
    cancelLabel: l10n.giveUp,
  );
  return ok ? true : null;
}
