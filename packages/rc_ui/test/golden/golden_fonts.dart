import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Testlerde gerçek yazı tipleri: gömülü Manrope ve simgeler (varsayılan test yazı tipi
/// her harfi kare çizer).
Future<void> loadRealFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifest.cast<Map<String, dynamic>>()) {
    var family = f['family'] as String;
    // Paketin kendi testinde aile adı öneksizdir; temada `packages/rc_ui/` öneki var.
    if (family == 'Manrope') family = 'packages/rc_ui/Manrope';
    final loader = FontLoader(family);
    for (final x in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(x['asset'] as String));
    }
    await loader.load();
  }
}
