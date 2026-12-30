import 'dart:ui' show lerpDouble;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/add_device_screen.dart';
import '../screens/panel/format.dart';
import '../state/active_transfers.dart';
import '../state/chat.dart';
import '../state/panel_providers.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import '../widgets/device_icon.dart';
import '../widgets/page_frame.dart';
import '../widgets/settings_group.dart';
import '../widgets/side_item.dart';
import '../widgets/unread_badge.dart';
import '../widgets/status_dot.dart';

/// Telefonun tam ekran menüsü. Menü düğmesi sayfadakiyle aynı yerdedir; yeniden basınca, sola
/// kaydırınca, alt menünün orta tuşuyla veya geri tuşuyla kapanır. Kaydırırken parmağı izler.
class PhoneMenu extends ConsumerStatefulWidget {
  const PhoneMenu({super.key, this.qrScanner});
  final QrScanner? qrScanner;

  @override
  ConsumerState<PhoneMenu> createState() => _PhoneMenuState();
}

class _PhoneMenuState extends ConsumerState<PhoneMenu>
    with SingleTickerProviderStateMixin {
  static const _fling = 365.0; // px/sn; Material çekmecesiyle aynı eşik
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      navProvider.select((n) => n.menuOpen),
      (_, open) => _settle(open),
    );
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _settle(bool open) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = open ? 1 : 0;
    } else {
      _open.animateTo(open ? 1 : 0, curve: Curves.easeOutCubic);
    }
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final open = v.abs() >= _fling ? v > 0 : _open.value >= 0.5;
    // Kapanırken yakalanıp açılan menüde gezinme durumu da "açık"a döner.
    ref.read(navProvider.notifier).setMenu(open);
    _settle(open);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _open,
    builder: (context, child) {
      if (_open.value == 0) return const SizedBox.shrink();
      return FractionalTranslation(
        translation: Offset(_open.value - 1, 0),
        child: GestureDetector(
          onHorizontalDragStart: (_) => _open.stop(),
          onHorizontalDragUpdate: (d) =>
              _open.value += (d.primaryDelta ?? 0) / context.size!.width,
          onHorizontalDragEnd: _dragEnd,
          onHorizontalDragCancel: () => _settle(ref.read(navProvider).menuOpen),
          child: Material(
            key: const Key('phoneMenu'),
            color: RcColors.of(context).ground,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              side: _open.value == 1
                  ? BorderSide.none
                  : BorderSide(color: RcColors.of(context).line),
              borderRadius: BorderRadius.horizontal(
                right: Radius.circular(lerpDouble(kBoxRadius, 0, _open.value)!),
              ),
            ),
            child: child,
          ),
        ),
      );
    },
    child: _MenuContent(qrScanner: widget.qrScanner),
  );
}

class _MenuContent extends ConsumerWidget {
  const _MenuContent({this.qrScanner});
  final QrScanner? qrScanner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final nav = ref.watch(navProvider);
    final go = ref.read(navProvider.notifier);
    final agents = ref.watch(pairedAgentsProvider).value ?? const [];
    final selected = agents
        .where((a) => a.deviceId == nav.deviceId)
        .firstOrNull;
    final others = [
      for (final a in agents)
        if (a.deviceId != nav.deviceId) a,
    ];
    final active = ref.watch(activeTransfersProvider);
    final p = pagePadding(context);
    return PageFrame(
      title: l10n.menuTitle,
      leading: SquareButton(
        icon: Icons.menu,
        tooltip: l10n.menuClose,
        onPressed: () => go.setMenu(false),
      ),
      actions: [
        SquareButton(
          icon: Icons.add,
          tooltip: l10n.addDevice,
          primary: true,
          onPressed: () {
            go.setMenu(false);
            openAddDevice(context, qrScanner: qrScanner);
          },
        ),
      ],
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          p,
          0,
          p,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (selected != null)
            Card(
              margin: const EdgeInsets.only(bottom: 20),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconTileBox(deviceIcon(selected.platform), size: 44),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selected.displayName,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              StatusDot(
                                ref.watch(presenceProvider(selected.deviceId)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _Sections(deviceId: selected.deviceId, now: nav.section),
                  ],
                ),
              ),
            ),
          if (others.isNotEmpty) ...[
            GroupTitle(l10n.otherDevices),
            for (final a in others)
              DeviceLine(
                name: a.displayName,
                platform: a.platform,
                presence: ref.watch(presenceProvider(a.deviceId)),
                onTap: () => go.openDevice(a.deviceId),
              ),
            const SizedBox(height: 12),
          ],
          const Divider(),
          const SizedBox(height: 8),
          for (final (icon, label, onTap, badge) in [
            (Icons.devices, l10n.allDevices, go.closeDevice, 0),
            (
              Icons.swap_vert,
              l10n.transfersTitle,
              () => go.openPage(RcPage.transfers),
              active,
            ),
            (
              Icons.smartphone,
              l10n.thisDeviceTitle,
              () => go.openSettings(SettingsSection.thisDevice),
              0,
            ),
            (
              Icons.tune,
              l10n.settingsTitle,
              () => go.openPage(RcPage.settings),
              0,
            ),
          ])
            SideItem(
              icon: icon,
              label: label,
              selected: false,
              minHeight: kTouchTarget,
              trailing: badge > 0 ? Badge(label: Text('$badge')) : null,
              onTap: onTap,
            ),
        ],
      ),
    );
  }
}

/// Seçili cihazın bölümleri; pasif olanın nedeni altında yazılır.
class _Sections extends ConsumerWidget {
  const _Sections({required this.deviceId, required this.now});
  final String deviceId;
  final DeviceSection now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final session = ref.watch(agentSessionProvider(deviceId));
    final caps = session is AsyncData
        ? ref.watch(capabilitiesProvider(deviceId)).value
        : null;
    final sections = visibleSections(
      caps,
      session.value?.info.platform,
      pc: false,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final two = MediaQuery.textScalerOf(context).scale(1) < 1.4;
        final w = two ? (box.maxWidth - 8) / 2 : box.maxWidth;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in sections)
              SizedBox(
                width: w,
                child: SideItem(
                  icon: s.def.icon,
                  label: s.def.label(l10n),
                  selected: s.def.id == now,
                  raised: true,
                  minHeight: 50,
                  disabledReason: s.enabled
                      ? null
                      : capabilityReason(l10n, s.state),
                  trailing: s.def.id == DeviceSection.messages
                      ? UnreadBadge(ref.watch(unreadProvider(deviceId)))
                      : null,
                  onTap: () =>
                      ref.read(navProvider.notifier).openSection(s.def.id),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Listede tek cihaz: tür simgesi, ad, ağ durumu.
class DeviceLine extends StatelessWidget {
  const DeviceLine({
    super.key,
    required this.name,
    required this.platform,
    required this.presence,
    required this.onTap,
  });
  final String name;
  final String? platform;
  final Presence presence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(kButtonRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              IconTileBox(
                deviceIcon(platform),
                size: 44,
                active: presence.online,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleMedium),
                    StatusDot(presence),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: RcColors.of(context).muted),
            ],
          ),
        ),
      ),
    ),
  );
}
