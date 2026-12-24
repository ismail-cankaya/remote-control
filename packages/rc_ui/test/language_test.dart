import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/panel/root_label.dart';
import 'package:rc_ui/src/widgets/weekdays.dart';

Map<String, String> _texts(String language) => {
  for (final MapEntry(:key, :value) in (jsonDecode(
    File('lib/l10n/rc_$language.arb').readAsStringSync(),
  ) as Map<String, dynamic>).entries)
    if (!key.startsWith('@')) key: value as String,
};

class _Store implements AppPrefsStore {
  String? saved;
  @override
  Future<String?> read() async => saved;
  @override
  Future<void> write(String json) async => saved = json;
}

void main() {
  final tr = lookupRcLocalizations(const Locale('tr'));
  final en = lookupRcLocalizations(const Locale('en'));

  test('İngilizce metinler eksiksiz; yer tutucular aynı', () {
    final a = _texts('tr'), b = _texts('en');
    expect(b.keys.toSet(), a.keys.toSet());
    Set<String> holes(String s) => {
      for (final m in RegExp(r'\{(\w+)[},]').allMatches(s))
        // Çoğul dallarının ilk sözcüğü yer tutucu değildir.
        if (!s.contains('=0{${m[1]}') && !s.contains('=1{${m[1]}')) m[1]!,
    };
    for (final MapEntry(:key, :value) in b.entries) {
      expect(holes(value), holes(a[key]!), reason: key);
      expect('\n'.allMatches(value).length, '\n'.allMatches(a[key]!).length);
      expect(value, isNot(matches('[çğışöüÇĞİŞÖÜ]')), reason: key);
    }
  });

  test('ajanın Türkçe hata metni İngilizce arayüze çıkmaz', () {
    const e = RcRemoteException(
      RcErrorCode.permissionDenied,
      'Bu işlem sonlandırılamaz',
    );
    expect(describeActionError(tr, e), 'Bu işlem sonlandırılamaz');
    expect(describeActionError(en, e), en.errPermission);
  });

  test('gün, tuş ve klasör adları seçili dilde', () async {
    await initializeDateFormatting();
    expect(weekdayName(tr, 1), 'Pzt');
    expect(weekdayName(en, 1), 'Mon');
    expect(comboLabel(en, ['ControlLeft', 'Space']), endsWith('+ Space'));
    FsRoot root(String label, FsRootKind kind) =>
        FsRoot(path: r'C:\', label: label, kind: kind);
    expect(
      rootLabel(en, root('Yerel Disk (C:)', FsRootKind.drive)),
      'Local Disk (C:)',
    );
    expect(
      rootLabel(en, root('Oyunlar (D:)', FsRootKind.drive)),
      'Oyunlar (D:)',
    );
    expect(rootLabel(en, root('Belgeler', FsRootKind.documents)), 'Documents');
    expect(rootLabel(tr, root('Belgeler', FsRootKind.documents)), 'Belgeler');
  });

  testWidgets('dil Görünüm sayfasından değişir, saklanır ve iletilir', (
    tester,
  ) async {
    final store = _Store();
    final sent = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPrefsStoreProvider.overrideWithValue(store),
          languageSyncProvider.overrideWith((ref) {
            sent.add(
              ref.watch(appPrefsProvider.select((p) => p.language)).name,
            );
          }),
        ],
        child: const RcApp(
          home: Scaffold(body: SingleChildScrollView(child: LookSettings())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tema'), findsOneWidget);
    await tester.ensureVisible(find.text('English'));
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Tema'), findsNothing);
    expect(find.text('Türkçe'), findsOneWidget);
    expect(jsonDecode(store.saved!), containsPair('language', 'en'));
    expect(sent, ['tr', 'en']);
  });
}
