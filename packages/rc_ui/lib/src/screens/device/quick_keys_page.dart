import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../nav/device_sections.dart';
import '../../state/app_prefs.dart';
import '../../state/quick_keys.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../panel/panel_common.dart';

/// Ana sayfadaki tuşun altında yazan.
String quickKeyHint(RcLocalizations l, DeviceSection s) => switch (s) {
  DeviceSection.input => l.overviewInput,
  DeviceSection.apps => l.overviewApps,
  DeviceSection.audio => l.overviewAudio,
  DeviceSection.power => l.overviewPower,
  DeviceSection.keys => l.overviewKeys,
  DeviceSection.networkGuard => l.overviewNetworkGuard,
  DeviceSection.shortcuts => l.overviewShortcuts,
  DeviceSection.messages => l.overviewMessages,
  DeviceSection.presentation => l.overviewPresentation,
  DeviceSection.gamepad => l.overviewGamepad,
  DeviceSection.photoBackup => l.overviewPhotoBackup,
  DeviceSection.folderSync => l.overviewFolderSync,
  DeviceSection.call => l.overviewCall,
  _ => '',
};

/// Ana sayfadaki tuşların sayısı ve sırası.
class QuickKeysPage extends ConsumerWidget {
  const QuickKeysPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final keys = ref.watch(appPrefsProvider.select((p) => p.quickKeys));
    final p = pagePadding(context);
    final text = Theme.of(context).textTheme;
    final n = keys.count;

    void save(QuickKeys next) => runAction(
      context,
      () => ref
          .read(appPrefsProvider.notifier)
          .change((a) => a.copyWith(quickKeys: next)),
    );
    String label(DeviceSection s) =>
        deviceSections.firstWhere((d) => d.id == s).label(l10n);

    Widget title(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(t, style: text.titleMedium),
    );
    Widget row(int i, {required bool on}) {
      final s = keys.order[i];
      return Material(
        key: ValueKey(s),
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsets.only(left: on ? 0 : 16, right: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                if (on)
                  // Ekran okuyucu okları kullanır.
                  ExcludeSemantics(
                    child: ReorderableDragStartListener(
                      index: i,
                      child: const SizedBox(
                        width: 48,
                        height: 56,
                        child: Icon(Icons.drag_indicator),
                      ),
                    ),
                  ),
                Icon(
                  deviceSections.firstWhere((d) => d.id == s).icon,
                  color: on
                      ? Theme.of(context).colorScheme.primary
                      : RcColors.of(context).muted,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(label(s), style: text.titleSmall)),
                if (on) ...[
                  IconButton(
                    tooltip: l10n.quickKeyUp(label(s)),
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: i == 0 ? null : () => save(keys.moved(i, i - 1)),
                  ),
                  IconButton(
                    tooltip: l10n.quickKeyDown(label(s)),
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: i == n - 1
                        ? null
                        : () => save(keys.moved(i, i + 1)),
                  ),
                ] else
                  IconButton(
                    tooltip: l10n.quickKeyAdd(label(s)),
                    icon: const Icon(Icons.add),
                    onPressed: () => save(keys.shown(s)),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: HelpTitle(l10n.quickKeys, topic: 'quick-keys'),
        actions: [
          TextButton(
            onPressed: keys.isDefault ? null : () => save(const QuickKeys()),
            child: Text(l10n.quickKeysReset),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          p,
          8,
          p,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          title(l10n.quickKeysCount),
          SegmentedButton<int>(
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            segments: [
              for (final c in QuickKeys.counts)
                ButtonSegment(value: c, label: Text('$c')),
            ],
            selected: {n},
            onSelectionChanged: (v) => save(keys.withCount(v.single)),
          ),
          title(l10n.quickKeysHome),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: n,
              itemBuilder: (_, i) => row(i, on: true),
              onReorderItem: (from, to) => save(keys.moved(from, to)),
            ),
          ),
          title(l10n.quickKeysOthers),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              l10n.quickKeysOthersHint,
              style: text.bodySmall?.copyWith(
                color: RcColors.of(context).muted,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = n; i < keys.order.length; i++) row(i, on: false),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
