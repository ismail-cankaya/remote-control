import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'admin_gateway.dart';
import 'desktop_shell_windows.dart';
import 'download_sink_windows.dart';

/// Uygulamaya özgü bağımlılıklar (main.dart `ProviderScope`'a verir).
final desktopOverrides = [
  downloadSinkProvider.overrideWithValue(WindowsDownloadSink()),
  desktopAdminGateway,
  desktopShellProvider.overrideWith((_) => WindowsDesktopShell()),
];

/// Windows kumanda uygulamasının kökü: tema, Türkçe yerelleştirme, gezinme.
/// `ProviderScope` içinde çalışır (bkz. main.dart).
class RcDesktopApp extends StatelessWidget {
  const RcDesktopApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const RcApp(home: PairingHost(child: _Shell()));
}

/// Sol gezinme: "Cihazlar" (bu PC'den başka cihazları kontrol) ve "Bu cihaz" (bu PC'nin ajanı).
class _Shell extends StatefulWidget {
  const _Shell();
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  var _index = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: NavigationRailLabelType.all,
            destinations: [
              NavigationRailDestination(
                icon: const Icon(Icons.devices),
                label: Text(l10n.devicesTitle),
              ),
              NavigationRailDestination(
                icon: const Icon(Icons.computer),
                label: Text(l10n.thisDeviceTitle),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          // IndexedStack: iki sekme de canlı kalır. "Bu cihaz" açık eşleştirme oturumunu ve
          // yönetim olaylarını dinlemeyi sürdürür; SAS onayı hangi sekmede olunursa olsun sorulur.
          Expanded(
            child: IndexedStack(
              index: _index,
              children: const [_Devices(), ThisDeviceScreen()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Seçili cihaz ya da Cihazlar listesi (yan menülü kabuk gelene kadar).
class _Devices extends ConsumerWidget {
  const _Devices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(navProvider.select((n) => n.deviceId));
    if (id == null) return const DevicesScreen();
    return DevicePage(
      key: ValueKey(id),
      deviceId: id,
      leading: SquareButton(
        icon: Icons.arrow_back,
        tooltip: RcLocalizations.of(context).goBack,
        onPressed: ref.read(navProvider.notifier).back,
      ),
      overview: (_, caps) => PhoneOverview(deviceId: id, caps: caps),
    );
  }
}
