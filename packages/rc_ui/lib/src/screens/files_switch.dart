import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../nav/nav_state.dart';
import '../state/active_transfers.dart';
import '../widgets/page_frame.dart';

/// Dosyalar sekmesinin iki görünümü: seçili cihazın dosyaları ve bütün aktarımlar.
class FilesSwitch extends ConsumerWidget {
  const FilesSwitch({super.key, required this.transfers, required this.child});
  final bool transfers;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final active = ref.watch(activeTransfersProvider);
    final p = pagePadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(p, 0, p, 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(l10n.panelFilesTab)),
                ButtonSegment(
                  value: true,
                  label: Text(
                    active > 0
                        ? '${l10n.transfersTitle} ($active)'
                        : l10n.transfersTitle,
                  ),
                ),
              ],
              selected: {transfers},
              onSelectionChanged: (s) {
                final nav = ref.read(navProvider.notifier);
                s.single
                    ? nav.openPage(RcPage.transfers)
                    : nav.openTab(RcTab.files);
              },
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
