import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../a11y_pages.dart';
import '../fakes.dart' show settle;
import 'golden_fonts.dart';

/// Yeniden üretmek için: `flutter test --update-goldens test/golden`.
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = _Tolerant(
      local.basedir.resolve('pages_golden_test.dart'),
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final phone in [true, false]) {
      final where = phone ? 'phone' : 'pc';
      testWidgets('$where ${mode.name}', (t) async {
        final nav = await pumpShell(
          t,
          phone: phone,
          size: phone ? const Size(390, 844) : const Size(1280, 800),
          prefs: AppPrefs(
            mode: mode,
            pinnedApps: samplePins,
            mirrorDevices: const {'tel'},
          ),
          pendingPower: false,
        );
        Future<void> shot(String page) async {
          await settle(t);
          await expectLater(
            find.byType(RcApp),
            matchesGoldenFile('images/${where}_${page}_${mode.name}.png'),
          );
        }

        await shot('devices');
        nav.openDevice('pc');
        await shot('overview');
        if (phone) {
          nav.setMenu(true);
          await shot('menu');
          nav.setMenu(false);
        }
        nav.openSection(DeviceSection.apps);
        await shot('apps');
        if (!phone) {
          nav.openDevice('tel', section: DeviceSection.notifications);
          await shot('notifications');
        }
        if (phone) {
          nav.openDevice('pc', section: DeviceSection.gamepad);
          await shot('gamepad');
          nav.closeDevice();
          final bt = btDeviceOf(t)..emit(btStates['hazır']!);
          await settle(t);
          await t.tap(find.text('Bluetooth ile kumanda'));
          await shot('bluetooth');
          bt.emit(btStates['bağlı']!);
          await shot('bluetooth_mouse');
          await t.tap(find.text('Klavye'));
          await shot('bluetooth_keyboard');
          t.state<NavigatorState>(find.byType(Navigator).first).pop();
          await settle(t);
        }
        nav.openSettings(phone ? null : SettingsSection.look);
        await shot('settings');
      });
    }
  }

  testWidgets('oyun kolu düzenleri', (t) async {
    final nav = await pumpShell(t, phone: true, size: const Size(844, 390));
    nav.openDevice('pc');
    await settle(t);
    final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
    Future<void> shot(String name, Widget page) async {
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => page)));
      await settle(t);
      await expectLater(
        find.byType(RcApp),
        matchesGoldenFile('images/pad_$name.png'),
      );
      navigator.pop();
      await settle(t);
    }

    for (final p in PadProfile.values) {
      final l = PadLayout.preset(p);
      await shot(p.name, GamepadScreen(deviceId: 'pc', layout: l));
    }
    await shot(
      'editor',
      LayoutEditorScreen(
        layout: PadLayout.preset(PadProfile.general).copyWith(name: 'Oyunum'),
      ),
    );
  });
}

/// Yazı kenarı yumuşatması işletim sistemine göre az değişir: noktaların %1'ine kadar fark
/// kabul edilir.
class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final r = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    final ok = r.passed || r.diffPercent <= 0.01;
    if (!ok) fail(await generateFailureOutput(r, golden, basedir));
    r.dispose();
    return ok;
  }
}
