import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';

/// Eşleşmiş ve ağda bulunan cihazların listesi. Faz 0'da yalnız boş durum.
class DevicesScreen extends StatelessWidget {
  const DevicesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.devicesTitle)),
      body: Center(child: Text(l10n.devicesEmpty)),
    );
  }
}
