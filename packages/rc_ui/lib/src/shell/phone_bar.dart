import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../nav/nav_state.dart';
import '../screens/section_pick.dart';
import '../state/active_transfers.dart';
import '../state/chat.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';

/// Telefonun alt menüsü: dört sekme, ortada tam ekran menüyü açıp kapatan büyük tuş. Tuşun altında
/// seçili cihazın adı yazar.
class PhoneBar extends ConsumerWidget {
  const PhoneBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final (tab, device, open) = ref.watch(
      navProvider.select((n) => (n.tab, n.deviceId, n.menuOpen)),
    );
    final name = device == null
        ? null
        : ref.watch(pairedAgentProvider(device))?.displayName;
    final active = ref.watch(activeTransfersProvider);
    Widget item(RcTab t, IconData icon, String label, {int badge = 0}) =>
        Expanded(
          child: _Item(
            label: label,
            selected: t == tab,
            onTap: () => openTab(ref, t),
            icon: Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              child: Icon(icon, size: 23),
            ),
          ),
        );
    return Material(
      color: c.surface,
      shape: Border(top: BorderSide(color: c.line)),
      child: SafeArea(
        top: false,
        // Beş sütun dar ekrana sığsın; Material'in alt menüsü de aynı sınırı koyar.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                item(RcTab.devices, Icons.devices, l10n.devicesTitle),
                item(
                  RcTab.files,
                  Icons.folder_outlined,
                  l10n.panelFilesTab,
                  badge: active,
                ),
                Expanded(
                  child: _MenuButton(
                    open: open,
                    name: name,
                    unread: device == null
                        ? 0
                        : ref.watch(unreadProvider(device)),
                    onTap: () => ref.read(navProvider.notifier).setMenu(!open),
                  ),
                ),
                item(
                  RcTab.balance,
                  Icons.hourglass_bottom_outlined,
                  l10n.navBalance,
                ),
                item(RcTab.settings, Icons.tune, l10n.settingsTitle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.icon,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final color = selected ? c.onSelected : c.muted;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  width: 52,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: selected ? c.selected : null,
                    shape: const StadiumBorder(),
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: color),
                    child: icon,
                  ),
                ),
                const SizedBox(height: 4),
                _label(context, label, color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.open,
    required this.name,
    required this.unread,
    required this.onTap,
  });
  final bool open;
  final String? name;

  /// Mesajlar menüdedir; okunmamış sayısı tuşta görünür.
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    return Semantics(
      key: const Key('menuButton'),
      button: true,
      expanded: open,
      label: [
        open ? l10n.menuClose : l10n.menuTitle,
        ?name,
        if (unread > 0) l10n.messagesUnread(unread),
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Badge(
                isLabelVisible: unread > 0 && !open,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: Container(
                  width: 60,
                  height: 44,
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    open ? Icons.close : Icons.menu,
                    size: 27,
                    color: c.onAccent,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              _label(context, name ?? l10n.menuTitle, c.ink),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _label(BuildContext context, String text, Color color) => Text(
  text,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  textAlign: TextAlign.center,
  style: Theme.of(context).textTheme.labelMedium
      ?.copyWith(color: color, fontWeight: FontWeight.w600),
);
