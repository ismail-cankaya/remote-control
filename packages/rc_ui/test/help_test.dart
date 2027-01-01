import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';
import 'golden/golden_fonts.dart';

final _libs = {
  for (final code in ['tr', 'en'])
    code: HelpLibrary(lookupRcLocalizations(Locale(code))),
};

Iterable<String> _texts(HelpTopic t) => [
  t.title,
  t.intro,
  for (final s in t.steps) ...[s.text, ?s.tag],
  ?t.note,
];

/// Ağaçtaki kesilmiş ya da sözcüğü ortadan bölünmüş yazılar.
List<String> _cut(WidgetTester t) {
  final out = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph &&
        (o.didExceedMaxLines ||
            o.getMinIntrinsicWidth(double.infinity) > o.size.width + 0.5)) {
      out.add(o.text.toPlainText());
    }
    o.visitChildren(visit);
  }

  visit(t.binding.rootElement!.renderObject!);
  return out;
}

/// Kullanılan paketin klasörü.
String _package(String name) {
  final config = File('.dart_tool/package_config.json').absolute;
  final list =
      (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
  final root = list.cast<Map>().firstWhere((p) => p['name'] == name)['rootUri'];
  return config.uri.resolve('$root').toFilePath();
}

void main() {
  setUpAll(loadRealFonts);

  void size(WidgetTester t, Size s) {
    t.view
      ..physicalSize = s
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  group('konular', () {
    test('kimlikler tek, bağlantılar geçerli, iki dilde aynı', () {
      final tr = _libs['tr']!, en = _libs['en']!;
      final ids = [for (final t in tr.all) t.id];
      expect(ids.toSet(), hasLength(ids.length));
      expect([for (final t in en.all) t.id], ids);
      for (final t in tr.all) {
        final other = en.byId(t.id)!;
        expect(t.steps, hasLength(other.steps.length), reason: t.id);
        expect(t.note == null, other.note == null, reason: t.id);
        expect(t.related, isNot(contains(t.id)));
        expect(t.related.toSet(), hasLength(t.related.length), reason: t.id);
        expect(t.title, isNot(other.title), reason: t.id);
      }
      expect(tr.topics.values.every((x) => x.isNotEmpty), isTrue);
    });

    test('ilgili konular var', () {
      final tr = _libs['tr']!;
      for (final t in tr.all) {
        for (final r in t.related) {
          expect(tr.byId(r), isNotNull, reason: '${t.id} → $r');
        }
      }
    });

    test('noktalı virgül, uzun çizgi ve parantez yok, yazılar kısa', () {
      for (final lib in _libs.values) {
        for (final t in lib.all) {
          expect(t.steps.length, inInclusiveRange(1, 5), reason: t.id);
          expect(t.title, isNot(endsWith('.')));
          for (final x in _texts(t)) {
            expect(x, isNot(matches(RegExp('[;—–()]'))), reason: t.id);
            expect(x.length, lessThanOrEqualTo(190), reason: '${t.id}: $x');
            expect(x, isNot(contains('’')), reason: '${t.id}: $x');
          }
        }
      }
    });

    test('kalın yazılan adlar uygulamadaki metinler', () {
      for (final MapEntry(key: code, value: lib) in _libs.entries) {
        final arbs = [
          'lib/l10n/rc_$code.arb',
          '${_package('digital_balance_ui')}/lib/l10n/balance_$code.arb',
        ];
        final labels = {
          for (final path in arbs)
            for (final MapEntry(:key, :value) in (jsonDecode(
              File(path).readAsStringSync(),
            ) as Map<String, dynamic>).entries)
              if (!key.startsWith('@')) value as String,
          // Güvenlik ağının metinleri kodun içinde, tx('tr', 'en') olarak durur.
          for (final f in Directory(
            '${_package('netguard_ui')}/lib/src',
          ).listSync().whereType<File>())
            for (final m in RegExp(
              r"'((?:[^'\\]|\\.)*)'",
            ).allMatches(f.readAsStringSync()))
              m[1]!.replaceAll(r"\'", "'"),
        };
        for (final t in lib.all) {
          for (final x in _texts(t)) {
            for (final m in HelpRich.mark.allMatches(x)) {
              if (m[1] case final name?) {
                expect(labels, contains(name), reason: '$code ${t.id}');
              }
            }
          }
        }
      }
    });

    test('arama', () {
      final tr = _libs['tr']!;
      final l = lookupRcLocalizations(const Locale('tr'));
      List<String> ids(String q) => [for (final t in tr.search(l, q)) t.id];
      expect(ids('bluetooth').first, 'bluetooth');
      expect(ids('BLUETOOTH'), ids('bluetooth'));
      expect(ids('Tailscale'), contains('outside'));
      expect(ids('gorunmuyor'), contains('not-listed'));
      expect(ids('SİYAH'), contains('black-screen'));
      expect(ids('kurmak telefona'), contains('install-phone'));
      expect(ids('olmayansözcük'), isEmpty);
      expect(ids('  '), isEmpty);
    });
  });

  for (final code in ['tr', 'en']) {
    for (final c in _libs[code]!.topics.keys) {
      testWidgets('resimler sığıyor: $code ${c.name}', (t) async {
        size(t, const Size(390, 844));
        final bad = <String>[];
        await t.pumpWidget(
          app(
            const SizedBox(),
            prefs: AppPrefs(language: AppLanguage.values.byName(code)),
          ),
        );
        for (final topic in _libs[code]!.topics[c]!) {
          for (final (i, s) in topic.steps.indexed) {
            await t.pumpWidget(
              app(
                Scaffold(body: Center(child: HelpArt(s.scene))),
                prefs: AppPrefs(language: AppLanguage.values.byName(code)),
              ),
            );
            await t.pump();
            final where = '${topic.id} ${i + 1}';
            if (t.takeException() != null) bad.add('$where taştı');
            for (final x in _cut(t)) {
              bad.add('$where kesildi: $x');
            }
          }
        }
        expect(bad, isEmpty);
      });
    }
  }

  Widget phone(Widget home) =>
      app(home, android: true, admin: FakeAdmin()..clients = []);

  testWidgets('telefonda başlık, konu, ilgili konu ve geri', (t) async {
    size(t, const Size(390, 844));
    await t.pumpWidget(phone(const HelpPage()));
    await settle(t);
    await t.tap(find.text('Kurulum'));
    await settle(t);
    await t.tap(find.text('Telefona kurmak'));
    await settle(t);
    expect(find.byType(HelpArticle), findsOneWidget);
    await t.ensureVisible(find.text('Bilgisayarı telefona eklemek'));
    await t.tap(find.text('Bilgisayarı telefona eklemek'));
    await settle(t);
    expect(find.textContaining('Bunu bir kez yaparsınız'), findsOneWidget);
    await t.tap(find.byTooltip('Geri'));
    await settle(t);
    expect(find.textContaining('APK dosyasıyla'), findsOneWidget);
    // Telefonun geri tuşu da bir adım döner.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(HelpArticle), findsNothing);
    expect(find.text('Telefona kurmak'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byKey(const Key('helpSearch')), findsOneWidget);
  });

  testWidgets('arama sonucu açılır, bulunamayınca yazar', (t) async {
    size(t, const Size(390, 844));
    await t.pumpWidget(phone(const HelpPage()));
    await settle(t);
    await t.enterText(find.byKey(const Key('helpSearch')), 'bluetooth');
    await settle(t);
    expect(find.text('Kurulum'), findsNothing);
    expect(find.text("Wi-Fi yokken Bluetooth'la bağlanmak"), findsOneWidget);
    await t.enterText(find.byKey(const Key('helpSearch')), 'xyzq');
    await settle(t);
    expect(find.textContaining('"xyzq" için bir konu yok'), findsOneWidget);
    await t.tap(find.byTooltip('Aramayı temizle'));
    await settle(t);
    expect(find.text('Kurulum'), findsOneWidget);
  });

  testWidgets('adımlar oynar, durur ve dokununca seçilir', (t) async {
    size(t, const Size(390, 1400));
    await t.pumpWidget(phone(const HelpPage(topic: 'add-pc')));
    await settle(t);
    int at() => t.widget<HelpDots>(find.byType(HelpDots)).at;
    expect(at(), 0);
    await t.tap(find.text('Oynat'));
    await t.pump();
    expect(find.text('Durdur'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(at(), 1);
    await t.tap(find.text('Durdur'));
    await t.pump(const Duration(seconds: 20));
    expect(at(), 1);
    await t.tap(find.text('Oynat'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 6));
    }
    expect(at(), 3);
    expect(find.text('Oynat'), findsOneWidget); // sonda kendisi durur
    await t.tap(find.textContaining('Kamerayı bilgisayardaki'));
    await settle(t);
    expect(at(), 2);
  });

  testWidgets('geniş ekranda liste ve anlatım yan yana', (t) async {
    size(t, const Size(1280, 800));
    await t.pumpWidget(app(const HelpPage()));
    await settle(t);
    expect(find.byType(HelpArticle), findsOneWidget);
    await t.ensureVisible(find.text('Sorun çözme'));
    await t.pump();
    await t.tap(find.text('Sorun çözme'));
    await settle(t);
    await t.tap(find.text('Ctrl+Alt+Del çalışmıyor'));
    await settle(t);
    expect(find.textContaining('önünüzdeki bilgisayarda'), findsOneWidget);
    expect(find.byKey(const Key('helpSearch')).hitTestable(), findsOneWidget);
    // En alttaki başlığın konuları da ekrana gelir.
    await t.tap(find.text('Sorun kaydını dosyaya almak'));
    await settle(t);
    expect(
      find.text('Sorun kaydını dosyaya almak').hitTestable(),
      findsWidgets,
    );
  });

  testWidgets('düğme ilgili sayfaya götürür, öbür cihazınkinde yoktur', (
    t,
  ) async {
    size(t, const Size(390, 1400));
    await t.pumpWidget(
      phone(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => openHelp(context, topic: 'permissions'),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.text('aç'));
    await settle(t);
    await t.ensureVisible(find.text('İlgili sayfayı aç'));
    await t.tap(find.text('İlgili sayfayı aç'));
    await settle(t);
    expect(find.byType(HelpPage), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app(const HelpPage(topic: 'permissions')));
    await settle(t);
    expect(find.text('İlgili sayfayı aç'), findsNothing);
  });

  testWidgets('Ayarlar’ın en üstünde, rehber ve sorun bildirme altta', (
    t,
  ) async {
    size(t, const Size(390, 1600));
    await t.pumpWidget(phone(const Scaffold(body: SettingsPage(wide: false))));
    await settle(t);
    expect(
      t.getTopLeft(find.text('Yardım')).dy,
      lessThan(t.getTopLeft(find.text('Bu cihaz')).dy),
    );
    await t.tap(find.text('Yardım'));
    await settle(t);
    expect(find.byType(HelpPage), findsOneWidget);
    expect(find.text('Rehberi yeniden aç'), findsOneWidget);
  });
}
