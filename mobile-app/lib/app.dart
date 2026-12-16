import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'download_sink_android.dart';
import 'qr_scanner_page.dart';

export 'qr_scanner_page.dart' show isPairingQr;

/// Uygulamaya özgü bağımlılıklar (main.dart `ProviderScope`'a verir).
final mobileOverrides = [
  downloadSinkProvider.overrideWithValue(AndroidDownloadSink()),
];

/// Android uygulamasının kökü: tema, Türkçe yerelleştirme, ilk ekran.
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
    home: const DevicesScreen(qrScanner: scanPairingQr),
  );
}
