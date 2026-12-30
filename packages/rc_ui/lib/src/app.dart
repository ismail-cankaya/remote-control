import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import 'l10n/rc_localizations.dart';
import 'shell/app_lock.dart';
import 'state/app_prefs.dart';
import 'state/view_cache.dart';
import 'theme.dart';

/// İki uygulamanın ortak kökü: seçilen tema ve dil.
class RcApp extends ConsumerWidget {
  const RcApp({super.key, required this.home});
  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (mode, theme, language) = ref.watch(
      appPrefsProvider.select((p) => (p.mode, p.theme, p.language)),
    );
    ref.watch(languageSyncProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => RcLocalizations.of(context).appTitle,
      locale: language.locale,
      localizationsDelegates: RcLocalizations.localizationsDelegates,
      supportedLocales: RcLocalizations.supportedLocales,
      theme: buildRcTheme(Brightness.light, theme),
      darkTheme: buildRcTheme(Brightness.dark, theme),
      themeMode: mode,
      home: home,
      builder: (_, child) => AppLock(child: child!),
    );
  }
}

/// Uygulamaların `main`'i: tercihleri okur (en çok 2 sn), sonra [app]'i açar; böylece ilk
/// karede yanlış tema görünmez. [viewCache]: süresi dolan dosyaları silinen önbellek.
Future<void> runRcApp(
  Widget app, {
  List<Override> overrides = const [],
  ViewCache? viewCache,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  registerRcLicenses();
  viewCache?.startCleaning();
  final prefs = await loadAppPrefs(SecureAppPrefsStore());
  runApp(
    ProviderScope(
      overrides: [
        initialAppPrefsProvider.overrideWithValue(prefs),
        ...overrides,
      ],
      child: app,
    ),
  );
}
