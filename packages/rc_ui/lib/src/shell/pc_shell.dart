import 'dart:async';

import 'package:digital_balance_ui/digital_balance_ui.dart'
    hide AllComputersPage, BalanceView, ChildPage, balanceProvider;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/balance_page.dart';
import '../screens/device/device_page.dart';
import '../screens/device/pc_overview.dart';
import '../screens/device/process_table.dart';
import '../screens/devices_screen.dart';
import '../screens/messages/conversations_page.dart';
import '../screens/panel/format.dart';
import '../screens/section_pick.dart';
import '../screens/transfers_page.dart';
import '../state/active_transfers.dart';
import '../state/app_prefs.dart';
import '../state/balance.dart';
import '../state/chat.dart';
import '../state/clipboard_sync.dart';
import '../state/desktop_tray.dart';
import '../state/incoming_calls.dart';
import '../state/notification_mirror.dart';
import '../state/panel_providers.dart';
import '../state/providers.dart';
import '../support/pc_call_page.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import '../widgets/device_icon.dart';
import '../widgets/motion.dart';
import '../widgets/page_frame.dart';
import '../widgets/side_item.dart';
import '../widgets/status_dot.dart';
import '../widgets/unread_badge.dart';
import 'incoming_call_bar.dart';
import 'lazy_stack.dart';
import 'pairing_host.dart';

/// Bundan dar pencerede yan menü kapalı başlar ve içeriğin üzerine açılır.
const kNarrowPc = 900.0;

/// PC kabuğu: tamamen kapanabilen yan menü (ADR-0036 §3).
class PcShell extends ConsumerStatefulWidget {
  const PcShell({super.key, required this.settings});
  final Widget settings;

  @override
  ConsumerState<PcShell> createState() => _PcShellState();
}

class _PcShellState extends ConsumerState<PcShell> {
  var _narrow = false;
  ProviderSubscription<void>? _mirror;
  ProviderSubscription<void>? _clipboard;
  ProviderSubscription<Object?>? _calls;
  StreamSubscription<void>? _chats;
  StreamSubscription<void>? _supportCalls;
  StreamSubscription<void>? _children;

  /// Gelen arama şeridi: üstte tam sayfa (ör. uzak ekran) varken de görünür.
  final _callBar = OverlayEntry(builder: (_) => const IncomingCallBar());
  var _callBarInserted = false;
  var _balanceOpen = false;
  StreamSubscription<void>? _status;

  @override
  void initState() {
    super.initState();
    // Kabuk durdukça yaşar. `ref.watch` değil: üstte tam sayfa varken durdurulurdu.
    final container = ProviderScope.containerOf(context, listen: false);
    _mirror = container.listen(notificationMirrorProvider, (_, _) {});
    _clipboard = container.listen(clipboardSyncProvider, (_, _) {});
    _calls = container.listen(ringingCallsProvider, (_, _) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Overlay.of(context, rootOverlay: true).insert(_callBar);
      _callBarInserted = true;
      if (container.read(desktopTrayProvider) case final tray?) {
        final nav = Navigator.of(context, rootNavigator: true);
        void open() => unawaited(
          openRequestedChat(container, nav, tray).catchError((Object _) {}),
        );
        _chats = tray.chatRequests.listen((_) => open());
        open(); // uygulama bildirimden açıldı
        void join() => unawaited(
          joinRequestedCall(container, nav, tray).catchError((Object _) {}),
        );
        _supportCalls = tray.callRequests.listen((_) => join());
        join(); // uygulama kabul edilen görüşme için açıldı
        _status = tray.statusRequests.listen((_) {
          if (_balanceOpen) return;
          _balanceOpen = true;
          unawaited(
            nav
                .push(
                  MaterialPageRoute<void>(builder: (_) => const ChildPage()),
                )
                .whenComplete(() => _balanceOpen = false),
          );
        });
        // Açmayı NotificationMirror yapar; parola ya da çocuk seçimi gerekiyorsa sayfa açılır.
        _children = tray.childRequests.listen((_) {
          final accounts = container.read(balanceProvider(null)).value;
          if (balanceTrayOpens(accounts) && !_balanceOpen) {
            _balanceOpen = true;
            unawaited(
              nav
                  .push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LocalBalancePage(),
                    ),
                  )
                  .whenComplete(() => _balanceOpen = false),
            );
          }
        });
      }
    });
    // Odak nerede olursa olsun çalışır; üstte pencere ya da uzak ekran varken karışmaz.
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _mirror?.close();
    _clipboard?.close();
    _calls?.close();
    unawaited(_chats?.cancel());
    unawaited(_supportCalls?.cancel());
    unawaited(_children?.cancel());
    unawaited(_status?.cancel());
    if (_callBarInserted) _callBar.remove();
    _callBar.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    final kb = HardwareKeyboard.instance;
    if (e.logicalKey == LogicalKeyboardKey.keyB &&
        kb.isControlPressed &&
        !kb.isAltPressed &&
        !kb.isShiftPressed &&
        !kb.isMetaPressed) {
      _toggle();
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.escape &&
        _narrow &&
        ref.read(navProvider).menuOpen) {
      ref.read(navProvider.notifier).setMenu(false);
      return true;
    }
    return false;
  }

  /// Dar pencerede geçici olarak açılır; genişte kapalı ya da açık kalması hatırlanır.
  void _toggle() {
    if (_narrow) {
      ref.read(navProvider.notifier).setMenu(!ref.read(navProvider).menuOpen);
    } else {
      ref
          .read(appPrefsProvider.notifier)
          .changeQuietly((p) => p.copyWith(sideMenuOpen: !p.sideMenuOpen));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final (page, device, section, overlay) = ref.watch(
      navProvider.select((n) => (n.page, n.deviceId, n.section, n.menuOpen)),
    );
    final pinned = ref.watch(appPrefsProvider.select((p) => p.sideMenuOpen));
    final size = MediaQuery.sizeOf(context);
    _narrow = size.width < kNarrowPc;
    final open = _narrow ? overlay : pinned;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    final width = 250.0 * scale;
    final still = MediaQuery.disableAnimationsOf(context);

    final content = ShellScope(
      leading: open && !_narrow
          ? null
          : SquareButton(
              icon: Icons.view_sidebar_outlined,
              tooltip: l10n.sideMenuShow,
              onPressed: _toggle,
            ),
      child: PageMotion(
        place: ref.watch(navProvider.select(motionPlace)),
        background: c.ground,
        child: LazyStack(
          index: page.index,
          builders: [
            (_) => device == null
                ? tabSections.contains(section)
                      ? SectionPickPage(section: section)
                      : const DevicesScreen()
                : DevicePage(
                    key: ValueKey(device),
                    deviceId: device,
                    overview: (_, caps) =>
                        PcOverview(deviceId: device, caps: caps),
                    processes: (_, caps) =>
                        ProcessTable(deviceId: device, caps: caps),
                  ),
            (_) => const TransfersPage(),
            (_) => widget.settings,
          ],
        ),
      ),
    );
    final menu = TweenAnimationBuilder<double>(
      tween: Tween(end: open ? 1 : 0),
      duration: still ? Duration.zero : kMotionOpen,
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => v == 0
          ? const SizedBox.shrink()
          : ClipRect(
              child: Align(
                alignment: Alignment.centerRight,
                widthFactor: v,
                child: child,
              ),
            ),
      child: SizedBox(
        width: width,
        child: _SideMenu(key: const Key('sideMenu'), onToggle: _toggle),
      ),
    );

    return PairingHost(
      child: Scaffold(
        backgroundColor: c.ground,
        // Dar ve geniş yerleşimde içerik aynı yerde durur: pencere boyutlanınca sayfa yeniden
        // kurulmaz, cihaz oturumu kapanmaz.
        body: Stack(
          fit: StackFit.expand,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_narrow) const SizedBox.shrink() else menu,
                Expanded(
                  child: ExcludeFocus(
                    excluding: _narrow && overlay,
                    child: content,
                  ),
                ),
              ],
            ),
            if (_narrow) ...[
              IgnorePointer(
                ignoring: !overlay,
                child: ExcludeSemantics(
                  excluding: !overlay,
                  child: GestureDetector(
                    onTap: _toggle,
                    behavior: HitTestBehavior.opaque,
                    child: Semantics(
                      label: l10n.menuClose,
                      button: true,
                      child: AnimatedOpacity(
                        opacity: overlay ? 1 : 0,
                        duration: still ? Duration.zero : kMotionOpen,
                        child: const ColoredBox(color: kMenuShade),
                      ),
                    ),
                  ),
                ),
              ),
              Align(alignment: Alignment.centerLeft, child: menu),
            ],
          ],
        ),
      ),
    );
  }
}

class _SideMenu extends ConsumerWidget {
  const _SideMenu({super.key, required this.onToggle});
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final nav = ref.watch(navProvider);
    final go = ref.read(navProvider.notifier);
    final agents = ref.watch(pairedAgentsProvider).value ?? const [];
    final active = ref.watch(activeTransfersProvider);
    final devices = nav.tab == RcTab.devices;
    return Material(
      color: c.surface,
      shape: Border(right: BorderSide(color: c.line)),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            sliver: SliverList.list(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: IconButton(
                    tooltip: l10n.sideMenuHide,
                    icon: const Icon(Icons.view_sidebar_outlined, size: 20),
                    onPressed: onToggle,
                  ),
                ),
                SideItem(
                  icon: Icons.grid_view_outlined,
                  label: l10n.allDevices,
                  selected: devices && nav.deviceId == null,
                  onTap: go.closeDevice,
                ),
                if (agents.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.devicesTitle,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: c.muted),
                      ),
                    ),
                  ),
                for (final a in agents) ...[
                  SideItem(
                    icon: deviceIcon(a.platform),
                    label: a.displayName,
                    selected: false,
                    trailing: StatusDot(
                      ref.watch(presenceProvider(a.deviceId)),
                      compact: true,
                    ),
                    onTap: () => go.openDevice(a.deviceId),
                  ),
                  if (a.deviceId == nav.deviceId)
                    _DeviceSections(
                      deviceId: a.deviceId,
                      now: devices ? nav.section : null,
                    ),
                ],
              ],
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SideItem(
                    icon: Icons.folder_outlined,
                    label: l10n.panelFilesTab,
                    selected: nav.tab == RcTab.files,
                    trailing: active > 0 ? Badge(label: Text('$active')) : null,
                    onTap: () => openTab(ref, RcTab.files),
                  ),
                  SideItem(
                    icon: Icons.hourglass_bottom_outlined,
                    label: l10n.sectionBalance,
                    selected: nav.tab == RcTab.balance,
                    onTap: () => openTab(ref, RcTab.balance),
                  ),
                  SideItem(
                    icon: Icons.tune,
                    label: l10n.settingsTitle,
                    selected: nav.tab == RcTab.settings,
                    trailing: UnreadBadge(ref.watch(unreadChatsProvider)),
                    onTap: () => openTab(ref, RcTab.settings),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceSections extends ConsumerWidget {
  const _DeviceSections({required this.deviceId, required this.now});
  final String deviceId;
  final DeviceSection? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final session = ref.watch(agentSessionProvider(deviceId));
    final caps = session is AsyncData
        ? ref.watch(capabilitiesProvider(deviceId)).value
        : null;
    return Column(
      children: [
        // Dosyalar ve Dijital denge menünün altındadır.
        for (final s in visibleSections(caps, session.value?.info.platform))
          if (!tabSections.contains(s.def.id))
            SideItem(
              icon: s.def.icon,
              label: s.def.label(l10n),
              indent: 16,
              selected: s.def.id == now,
              disabledReason: s.enabled
                  ? null
                  : capabilityReason(l10n, s.state),
              trailing: s.def.id == DeviceSection.messages
                  ? UnreadBadge(ref.watch(unreadProvider(deviceId)))
                  : null,
              onTap: () => ref.read(navProvider.notifier).openSection(s.def.id),
            ),
      ],
    );
  }
}
