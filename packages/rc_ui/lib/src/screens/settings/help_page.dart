import 'package:material_ui/material_ui.dart';

import '../../guide/first_device.dart';
import '../../l10n/rc_localizations.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/settings_group.dart';

/// Ayarlar → Hakkında → Yardım konuları: kılavuzun kısa hâli; internet gerektirmez.
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = RcLocalizations.of(context);
    final p = pagePadding(context);
    final topics = [
      (l.helpPairing, [l.helpPairing1, l.helpPairing2, l.helpPairing3]),
      (
        l.helpConnection,
        [l.helpConnection1, l.helpConnection2, l.helpConnection3],
      ),
      (l.helpScreen, [l.helpScreen1, l.helpScreen2, l.helpScreen3]),
      (l.helpFiles, [l.helpFiles1, l.helpFiles2, l.helpFiles3]),
      (
        l.helpPermissions,
        [l.helpPermissions1, l.helpPermissions2, l.helpPermissions3],
      ),
    ];
    return Scaffold(
      body: PageFrame(
        title: l.helpTopics,
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l.goBack,
          onPressed: () => Navigator.of(context).pop(),
        ),
        child: ListView(
          padding: EdgeInsets.fromLTRB(p, 0, p, 24),
          children: [
            for (final (title, lines) in topics)
              Align(
                alignment: AlignmentDirectional.topStart,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 860),
                  width: double.infinity,
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RcBox(
                    title: title,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final t in lines)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(t),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            const SettingsGroup(children: [GuideAgainRow()]),
          ],
        ),
      ),
    );
  }
}
