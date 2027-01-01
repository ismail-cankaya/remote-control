import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../help/scene.dart';
import '../l10n/rc_localizations.dart';
import '../screens/settings/help_page.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'first_open.dart';

/// Cihaz yokken Cihazlar'da duran kart: ne yapılacağı, ekleme düğmesi ve yardım.
class FirstDeviceCard extends ConsumerWidget {
  const FirstDeviceCard({super.key, required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            l.devicesFirstTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 4),
        Text(l.devicesFirstBody, style: TextStyle(color: c.muted)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onAdd,
          child: Text(l.addDevice, textAlign: TextAlign.center),
        ),
      ],
    );
    final art = HelpArt(
      HelpScene(
        phone ? null : HelpScreen([HButton(l.addDevice, hit: true)]),
        phone ? HelpScreen([HButton(l.scanQr, hit: true)]) : null,
        leftOn: !phone,
        rightOn: phone,
        link: HelpLink.dots,
      ),
    );
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RcBox(
              child: LayoutBuilder(
                builder: (context, box) => box.maxWidth >= 600
                    ? Row(
                        children: [
                          Expanded(child: art),
                          const SizedBox(width: 24),
                          Expanded(child: text),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [art, const SizedBox(height: 16), text],
                      ),
              ),
            ),
            const SizedBox(height: 16),
            SettingsGroup(
              children: [
                NavRow(
                  icon: Icons.help_outline,
                  title: l.devicesFirstHow,
                  onTap: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(builder: (_) => const HelpPage()),
                  ),
                ),
                const GuideAgainRow(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Rehberi yeniden aç" satırı.
class GuideAgainRow extends StatelessWidget {
  const GuideAgainRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l = RcLocalizations.of(context);
    return NavRow(
      icon: Icons.auto_stories_outlined,
      title: l.guideAgain,
      subtitle: l.guideAgainHint,
      onTap: () => openGuide(context),
    );
  }
}
