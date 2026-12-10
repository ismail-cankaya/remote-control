import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

Widget _app(Widget home, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      locale: const Locale('tr'),
      localizationsDelegates: RcLocalizations.localizationsDelegates,
      supportedLocales: RcLocalizations.supportedLocales,
      theme: buildRcTheme(brightness),
      home: home,
    );

void main() {
  testWidgets('Cihazlar ekranı Türkçe başlık ve boş durum gösterir', (t) async {
    await t.pumpWidget(_app(const DevicesScreen()));
    await t.pumpAndSettle();
    expect(find.text('Cihazlar'), findsOneWidget);
    expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
  });

  test('desteklenen tek dil Türkçe', () {
    expect(RcLocalizations.supportedLocales, [const Locale('tr')]);
  });

  test('tema istenen parlaklıkta Material 3', () {
    final dark = buildRcTheme(Brightness.dark);
    expect(dark.useMaterial3, isTrue);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(buildRcTheme(Brightness.light).colorScheme.brightness,
        Brightness.light);
  });
}
