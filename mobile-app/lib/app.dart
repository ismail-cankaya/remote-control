import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';
import 'agent_header.dart';
import 'download_sink_android.dart';
import 'qr_scanner_page.dart';

export 'qr_scanner_page.dart' show isPairingQr;

/// Uygulamaya özgü bağımlılıklar (main.dart `ProviderScope`'a verir).
final mobileOverrides = [
  downloadSinkProvider.overrideWithValue(AndroidDownloadSink()),
  mobileAdminGateway,
];

/// Android uygulamasının kökü: tema, Türkçe yerelleştirme, iki bölümlü kabuk.
/// `ProviderScope` içinde çalışır (bkz. main.dart).
class RcMobileApp extends StatelessWidget {
  const RcMobileApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => RcLocalizations.of(context).appTitle,
    locale: const Locale('tr'),
    localizationsDelegates: RcLocalizations.localizationsDelegates,
    supportedLocales: RcLocalizations.supportedLocales,
    theme: buildRcTheme(Brightness.light),
    darkTheme: buildRcTheme(Brightness.dark),
    home: const _Shell(),
  );
}

/// Alt gezinme: "Cihazlar" (bu telefondan PC'leri kontrol) ve "Bu cihaz" (telefonun ajanı:
/// aç/kapa, eşleştirme, eşleşmiş kumandalar, izinler). İki sekme `IndexedStack` ile canlı
/// kalır; SAS onayı hangi sekmede olunursa olsun sorulur.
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
      body: IndexedStack(
        index: _index,
        children: const [
          DevicesScreen(qrScanner: scanPairingQr),
          ThisDeviceScreen(header: AgentHeader()),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.devices),
            label: l10n.devicesTitle,
          ),
          NavigationDestination(
            icon: const Icon(Icons.smartphone),
            label: l10n.thisDeviceTitle,
          ),
        ],
      ),
    );
  }
}
