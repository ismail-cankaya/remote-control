import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../widgets/settings_group.dart';

/// Sorunların bildirileceği adres (e-posta ya da sayfa). **Tek yer burasıdır.** Boşken uygulamada
/// "Sorun bildir" görünmez.
const kReportAddress = '';

/// Testte değiştirilebilsin diye.
final reportAddressProvider = Provider<String>((_) => kReportAddress);

/// Yardımın altındaki "Sorun bildir": adresi gösterir, dokununca kopyalar.
class ReportRow extends ConsumerWidget {
  const ReportRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = RcLocalizations.of(context);
    final address = ref.watch(reportAddressProvider);
    return NavRow(
      icon: Icons.outlined_flag,
      title: l.helpReport,
      subtitle: address,
      onTap: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        await Clipboard.setData(ClipboardData(text: address));
        messenger?.showSnackBar(SnackBar(content: Text(l.addressCopied)));
      },
    );
  }
}
