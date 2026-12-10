import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Windows kumanda uygulamasının kökü: tema, Türkçe yerelleştirme, ilk ekran.
class RcDesktopApp extends StatelessWidget {
  const RcDesktopApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        onGenerateTitle: (context) => RcLocalizations.of(context).appTitle,
        locale: const Locale('tr'),
        localizationsDelegates: RcLocalizations.localizationsDelegates,
        supportedLocales: RcLocalizations.supportedLocales,
        theme: buildRcTheme(Brightness.light),
        darkTheme: buildRcTheme(Brightness.dark),
        home: const DevicesScreen(),
      );
}
