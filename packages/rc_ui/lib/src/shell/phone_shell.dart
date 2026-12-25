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
import '../screens/transfers_page.dart';
import '../state/active_transfers.dart';
import '../state/clipboard_sync.dart';
import '../state/home_shortcuts.dart';
import '../state/pc_alerts.dart';
import '../state/folder_sync.dart';
import '../state/photo_backup.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/page_frame.dart';
import 'lazy_stack.dart';
import 'pairing_host.dart';
import 'phone_menu.dart';

/// Telefon kabuğu: alt menü ve cihaz içinde tam ekran menü (ADR-0036 §3). Geri tuşu
/// [NavNotifier.back]'e bağlıdır.
class PhoneShell extends ConsumerStatefulWidget {
  const PhoneShell({
    super.key,
    this.qrScanner,
    required this.thisDevice,
    required this.settings,
  });
  final QrScanner? qrScanner;
  final Widget thisDevice;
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
    container
        .read(pcAlertsProvider)
        ?.listen(
          open(DeviceSection.messages),
          open(DeviceSection.balance),
          open(DeviceSection.networkGuard),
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
    final (page, device, menuOpen, canBack) = ref.watch(
      navProvider.select((n) => (n.page, n.deviceId, n.menuOpen, n.canGoBack)),
    );
    final nav = ref.read(navProvider.notifier);
    final active = ref.watch(activeTransfersProvider);
    return PairingHost(
      child: PopScope(
        canPop: !canBack,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) nav.back();
        },
        child: Material(
          color: RcColors.of(context).ground,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: menuOpen,
                child: ExcludeSemantics(
                  excluding: menuOpen,
                  child: Scaffold(
                    body: LazyStack(
                      index: page.index,
                      builders: [
                        (_) => device == null
                            ? DevicesScreen(qrScanner: widget.qrScanner)
                            : DevicePage(
                                key: ValueKey(device),
                                deviceId: device,
                                leading: SquareButton(
                                  icon: Icons.menu,
                                  tooltip: l10n.menuTitle,
                                  onPressed: () => nav.setMenu(true),
                                ),
                                overview: (_, caps) =>
                                    PhoneOverview(deviceId: device, caps: caps),
                              ),
                        (_) => const TransfersPage(),
                        (_) => widget.thisDevice,
                        (_) => widget.settings,
                      ],
                    ),
                    bottomNavigationBar: NavigationBar(
                      selectedIndex: page.index,
                      onDestinationSelected: (i) {
                        // Açık sayfaya yeniden dokunmak onun başına döner.
                        if (i == RcPage.devices.index &&
                            page == RcPage.devices) {
                          nav.closeDevice();
                        } else {
                          nav.openPage(RcPage.values[i]);
                        }
                      },
                      destinations: [
                        NavigationDestination(
                          icon: const Icon(Icons.devices),
                          label: l10n.devicesTitle,
                        ),
                        NavigationDestination(
                          icon: Badge(
                            isLabelVisible: active > 0,
                            label: Text('$active'),
                            child: const Icon(Icons.swap_vert),
                          ),
                          label: l10n.transfersTitle,
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.smartphone),
                          label: l10n.thisDeviceTitle,
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.tune),
                          label: l10n.settingsTitle,
                        ),
                      ],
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
