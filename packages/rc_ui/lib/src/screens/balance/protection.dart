import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../widgets/settings_group.dart';

/// Koruma rehberi (5.6.6, ADR-0075): sınırın aşılabileceği açık kapılar ve kapatma adımları.
/// Adımları ebeveyn uygular; uygulama Windows ayarı değiştirmez.
class ProtectionPage extends StatelessWidget {
  const ProtectionPage({super.key, required this.doors});
  final List<BalanceDoor> doors;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.protectTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                    child: Text(l10n.protectHint),
                  ),
                  SettingsGroup(
                    title: l10n.protectDoors,
                    children: [
                      if (doors.isEmpty)
                        SettingRow(
                          leading: const Icon(Icons.check_circle_outline),
                          title: l10n.protectNoDoors,
                          subtitle: l10n.protectNoDoorsHint,
                        ),
                      for (final d in doors)
                        if (_door(l10n, d) case (final title, final hint))
                          SettingRow(
                            leading: Icon(
                              Icons.meeting_room_outlined,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            title: title,
                            subtitle: hint,
                          ),
                    ],
                  ),
                  SettingsGroup(
                    title: l10n.protectSteps,
                    children: [
                      for (final (title, steps) in [
                        (l10n.protectAccount, l10n.protectAccountSteps),
                        (l10n.protectUac, l10n.protectUacSteps),
                        (l10n.protectPhone, l10n.protectPhoneSteps),
                        (l10n.protectSafe, l10n.protectSafeSteps),
                      ])
                        ExpansionTile(
                          title: Text(title),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            16,
                          ),
                          expandedCrossAxisAlignment:
                              CrossAxisAlignment.stretch,
                          children: [SelectableText(steps)],
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(l10n.protectAlerts),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static (String, String)? _door(RcLocalizations l10n, BalanceDoor d) =>
      switch (d.kind) {
        'admin' => (
          l10n.protectDoorAdmin(d.account ?? ''),
          l10n.protectDoorAdminHint,
        ),
        'uac' => (l10n.protectDoorUac, l10n.protectDoorUacHint),
        'unlimited' => (
          l10n.protectDoorUnlimited(d.account ?? ''),
          l10n.protectDoorUnlimitedHint,
        ),
        _ => null, // daha yeni bilgisayar
      };
}
