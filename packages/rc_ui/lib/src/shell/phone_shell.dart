import '../screens/settings/lock_page.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/add_device_screen.dart';
import '../screens/device/device_page.dart';
import '../screens/device/phone_overview.dart';
import '../screens/devices_screen.dart';
import '../screens/section_pick.dart';
import '../screens/transfers_page.dart';
import '../state/clipboard_sync.dart';
import '../state/folder_sync.dart';
import '../state/home_shortcuts.dart';
import '../state/pc_alerts.dart';
import '../state/photo_backup.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/device_chips.dart';
import '../widgets/motion.dart';
import '../widgets/page_frame.dart';
import 'lazy_stack.dart';
import 'pairing_host.dart';
import 'phone_bar.dart';
import 'phone_menu.dart';

/// Telefon kabuğu: alt menü ([PhoneBar]) ve onun ortasından açılan tam ekran menü (ADR-0036 §3). Geri tuşu
/// [NavNotifier.back]'e bağlıdır.
class PhoneShell extends ConsumerStatefulWidget {
  const PhoneShell({super.key, this.qrScanner, required this.settings});
  final QrScanner? qrScanner;
  final Widget settings;

  @override
  ConsumerState<PhoneShell> createState() => _PhoneShellState();
}

class _PhoneShellState extends ConsumerState<PhoneShell> {
  ProviderSubscription<void>? _clipboard, _backup, _sync, _alerts, _shortcuts;

  @override
  void initState() {
    super.initState();
    // `ref.watch` değil: üstte tam sayfa varken durdurulurdu (bkz. PcShell).
    final container = ProviderScope.containerOf(context, listen: false);
    _clipboard = container.listen(clipboardSyncProvider, (_, _) {});
    _backup = container.listen(autoBackupSyncProvider, (_, _) {});
    _sync = container.listen(folderSyncAgentsProvider, (_, _) {});
    _alerts = container.listen(pcAlertsSyncProvider, (_, _) {});
    _shortcuts = container.listen(homeShortcutsSyncProvider, (_, _) {});
    void Function(String) open(DeviceSection section) => (id) async {
      final agents = await container.read(pairedAgentsProvider.future);
      if (!mounted || agents.every((a) => a.deviceId != id)) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      container.read(navProvider.notifier).openDevice(id, section: section);
    };
    container.read(pcAlertsProvider)?.listen(
      open(DeviceSection.messages),
      open(DeviceSection.balance),
      open(DeviceSection.networkGuard),
      (id) async {
        final agents = await container.read(pairedAgentsProvider.future);
        final a = agents.where((a) => a.deviceId == id).firstOrNull;
        if (!mounted || a == null) return;
        Navigator.of(context).popUntil((r) => r.isFirst);
        unawaited(
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => LockPage(a))),
        );
      },
    );
    container.read(homeShortcutsProvider)?.listen((open) {
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      unawaited(openFromHomeShortcut(container, open));
    });
  }

  @override
  void dispose() {
    _clipboard?.close();
    _backup?.close();
    _sync?.close();
    _alerts?.close();
    _shortcuts?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final (page, device, section, menuOpen, canBack) = ref.watch(
      navProvider.select(
        (n) => (n.page, n.deviceId, n.section, n.menuOpen, n.canGoBack),
      ),
    );
    final place = ref.watch(navProvider.select(motionPlace));
    final nav = ref.read(navProvider.notifier);
    return PairingHost(
      child: PopScope(
        canPop: !canBack,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) nav.back();
        },
        child: Scaffold(
          backgroundColor: RcColors.of(context).ground,
          // Alt menü, tam ekran menü açıkken de yerinde durur: aynı tuş kapatır.
          bottomNavigationBar: const PhoneBar(),
          body: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: menuOpen,
                child: ExcludeSemantics(
                  excluding: menuOpen,
                  child: ShellScope(
                    leading: SquareButton(
                      icon: Icons.menu,
                      tooltip: l10n.menuTitle,
                      onPressed: () => nav.setMenu(true),
                    ),
                    child: PageMotion(
                      place: place,
                      background: RcColors.of(context).ground,
                      child: LazyStack(
                        index: page.index,
                        builders: [
                          (_) => device != null
                              ? DevicePage(
                                  key: ValueKey(device),
                                  deviceId: device,
                                  header: DeviceChips(
                                    selected: device,
                                    onPick: nav.openDevice,
                                    onAll: nav.closeDevice,
                                  ),
                                  overview: (_, caps) => PhoneOverview(
                                    deviceId: device,
                                    caps: caps,
                                  ),
                                )
                              : tabSections.contains(section)
                              ? SectionPickPage(
                                  section: section,
                                  qrScanner: widget.qrScanner,
                                )
                              : DevicesScreen(qrScanner: widget.qrScanner),
                          (_) => const TransfersPage(),
                          (_) => widget.settings,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              PhoneMenu(qrScanner: widget.qrScanner),
            ],
          ),
        ),
      ),
    );
  }
}
