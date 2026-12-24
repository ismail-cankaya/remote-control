import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'admin_gateway.dart';
import 'desktop_shell_windows.dart';
import 'download_sink_windows.dart';
import 'file_opener_windows.dart';
import 'tray_windows.dart';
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
  bluetoothTunnelProvider.overrideWithValue(
    const ChannelBluetoothTunnel(toPhones: true),
  ),
  desktopTrayProvider.overrideWith((_) => WindowsTray()),
  virtualCameraProvider.overrideWith((_) => WindowsVirtualCamera()),
];

/// Windows kumanda uygulamasının kökü: tema, Türkçe yerelleştirme, yan menülü kabuk.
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
