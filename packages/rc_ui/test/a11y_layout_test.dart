import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'a11y_pages.dart';
import 'fakes.dart' show FakeSasSession, settle;

const _phone = Size(360, 640);
const _pc = Size(1280, 800);

void main() {
  for (final (name, phone, size, scale) in [
    ('telefon, yazı 2,0', true, _phone, 2.0),
    ('PC, yazı 2,0', false, _pc, 2.0),
    ('PC 640×480', false, const Size(640, 480), 1.0),
  ]) {
    testWidgets('taşma yok: $name', (t) async {
      final problems = <String>[];
      final nav = await pumpShell(
        t,
        phone: phone,
        size: size,
        textScale: scale,
        guard: true,
      );
      await visitPages(
        t,
        nav,
        phone: phone,
        visit: (page) async {
          final e = t.takeException();
          if (e != null) {
            problems.add('[$page] ${'$e'.split('\n').take(3).join(' ')}');
          }
        },
      );
      if (problems.isNotEmpty) fail(problems.join('\n'));
    });
  }

  testWidgets('taşma yok: eşleştirme penceresi, yazı 2,0', (t) async {
    await pumpShell(t, phone: true, size: _phone, textScale: 2);
    final context = t.element(find.byType(PhoneShell));
    unawaited(showSasDialog(context, FakeSasSession('042684')));
    await settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('042 684'), findsOneWidget);
  });

  test('sabit renk yalnız temada ve uzak görüntünün zemininde', () {
    // Uzak görüntünün siyah zemini ve üzerindeki yazılar temadan bağımsızdır.
    const allowed = {
      'lib/src/screen/screen_view_screen.dart',
      'lib/src/screen/android_side_bar.dart',
      'lib/src/screen/screen_zoom_view.dart',
      'lib/src/screen/stats_overlay.dart',
      'lib/src/screens/device/camera_page.dart',
      'lib/src/support/call_video.dart',
      // Uygulamanın simgesi ve örnek QR her temada aynı renktedir.
      'lib/src/guide/app_mark.dart',
      'lib/src/help/sample_qr.dart',
    };
    final fixed = RegExp(r'(?<![A-Za-z])Colors\.|(?<![A-Za-z])Color\(0x');
    final bad = <String>[];
    for (final root in ['.', '../../mobile-app', '../../desktop-app']) {
      for (final f
          in Directory('$root/lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final path = f.path.replaceAll(r'\', '/').replaceFirst('./', '');
        if (allowed.contains(path) || path.startsWith('lib/src/theme')) {
          continue;
        }
        for (final (i, line) in f.readAsLinesSync().indexed) {
          if (fixed.hasMatch(line)) bad.add('$path:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  group('PC klavyesi', () {
    /// Tab ile [label] yazılı ya da ipuçlu öğeye gelir; gelemezse testi düşürür.
    Future<void> tabTo(WidgetTester t, Finder target) async {
      for (var i = 0; i < 80; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        final ctx = FocusManager.instance.primaryFocus?.context;
        if (ctx == null) continue;
        final here = find.byElementPredicate((e) => e == ctx);
        // Odak, aranan öğenin çevresinde (InkWell) ya da içinde (düğme) olabilir.
        for (final f in [
          find.descendant(of: here, matching: target, matchRoot: true),
          find.ancestor(of: here, matching: target),
        ]) {
          if (f.evaluate().isNotEmpty) return;
        }
      }
      fail('Tab ile ulaşılamadı: $target');
    }

    Future<void> enter(WidgetTester t) async {
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(t);
    }

    testWidgets('menü, kutu ve ayarlar Tab ve Enter ile', (t) async {
      final nav = await pumpShell(t, phone: false, size: _pc);
      await tabTo(t, find.text('Çalışma PC'));
      await enter(t);
      expect(nav.state.deviceId, 'pc');
      await tabTo(t, find.text('Dosyalar'));
      await enter(t);
      expect(nav.state.section, DeviceSection.files);
      await tabTo(t, find.text('Ayarlar'));
      await enter(t);
      expect(nav.state.page, RcPage.settings);
      await tabTo(t, find.text('Ekran ve kontrol'));
      await enter(t);
      expect(nav.state.settings, SettingsSection.screen);
      await tabTo(t, find.text('Tam ekran başlat'));
      await enter(t);
      expect(
        t
            .widget<SwitchRow>(
              find.ancestor(
                of: find.text('Tam ekran başlat'),
                matching: find.byType(SwitchRow),
              ),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('işlem tablosunda ok tuşları odağı satırlarda gezdirir', (
      t,
    ) async {
      final nav = await pumpShell(t, phone: false, size: _pc);
      nav.openDevice('pc', section: DeviceSection.apps);
      nav.setAppsView(AppsView.processes);
      await settle(t);
      await tabTo(t, find.byType(KillButton));
      final before = FocusManager.instance.primaryFocus!.rect.top;
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(FocusManager.instance.primaryFocus!.rect.top, greaterThan(before));
    });

    testWidgets('odak halkası görünür', (t) async {
      await pumpShell(t, phone: false, size: _pc);
      await tabTo(t, find.text('Çalışma PC'));
      final theme = Theme.of(t.element(find.byType(PcShell)));
      expect(theme.focusColor.a, greaterThan(0.2));
    });
  });
}
