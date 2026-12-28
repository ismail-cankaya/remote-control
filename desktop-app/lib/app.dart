import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'admin_gateway.dart';
import 'desktop_shell_windows.dart';
import 'download_sink_windows.dart';
import 'file_opener_windows.dart';
import 'tray_windows.dart';
import 'updater_windows.dart';
import 'virtual_camera_windows.dart';

/// Dokununca açılan dosyalar ve önbelleği (ADR-0045).
final desktopFileOpener = WindowsFileOpener();

/// Uygulamaya özgü bağımlılıklar (main.dart `ProviderScope`'a verir).
final desktopOverrides = [
  downloadSinkProvider.overrideWith(
    (ref) => WindowsDownloadSink(
      customDir: () => ref.read(appPrefsProvider).downloadDir,
    ),
  ),
  localFileOpenerProvider.overrideWithValue(desktopFileOpener),
  desktopAdminGateway,
  desktopShellProvider.overrideWith((_) => WindowsDesktopShell()),
  guardInstallerProvider.overrideWith(
    (ref) => switch (ref.watch(desktopShellProvider)) {
      final GuardInstaller i => i,
      _ => null,
    },
  ),
  balanceInstallerProvider.overrideWithValue(const WindowsBalanceInstaller()),
  appUpdaterProvider.overrideWithValue(const WindowsUpdater()),
  bluetoothTunnelProvider.overrideWithValue(
    const ChannelBluetoothTunnel(toPhones: true),
  ),
  desktopTrayProvider.overrideWith((_) => WindowsTray()),
  languageSyncProvider.overrideWith(syncDesktopLanguage),
  virtualCameraProvider.overrideWith((_) => WindowsVirtualCamera()),
];

/// Dili tepsi menüsüne ve servise iletir. Servise her değişiklikte bir kez yazılır: aynı
/// bilgisayarda başka dilde açık ikinci bir uygulama varsa ikisi birbirini geri almaz.
void syncDesktopLanguage(Ref ref) {
  final language = ref.watch(appPrefsProvider.select((p) => p.language)).name;
  if (ref.watch(desktopTrayProvider) case final WindowsTray tray) {
    unawaited(tray.setLanguage(language).catchError((Object _) {}));
  }
  var sent = false;
  ref.listen(agentSettingsProvider, (_, now) {
    final have = now.value?.language;
    if (sent || have == null) return;
    sent = true;
    if (have == language) return;
    unawaited(
      ref
          .read(agentSettingsProvider.notifier)
          .save((gw) => (gw as ElevationGateway).setLanguage(language))
          .catchError((Object _) {}),
    );
  }, fireImmediately: true);
}

/// Windows kumanda uygulamasının kökü: tema, dil, yan menülü kabuk.
/// `ProviderScope` içinde çalışır (bkz. main.dart).
class RcDesktopApp extends StatelessWidget {
  const RcDesktopApp({super.key});

  @override
  Widget build(BuildContext context) => const RcApp(
    home: PcShell(
      thisDevice: ThisDeviceScreen(),
      settings: SettingsPage(wide: true),
    ),
  );
}
