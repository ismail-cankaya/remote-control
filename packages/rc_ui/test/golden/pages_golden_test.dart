import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import '../a11y_pages.dart';
import '../fakes.dart' show FakeElevation, settle;
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Yeniden üretmek için: `flutter test --update-goldens test/golden`.
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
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
          await settle(t);
          await t.tap(find.text('Düzenle'));
          await shot('quick_keys');
          t.state<NavigatorState>(find.byType(Navigator).first).pop();
          await settle(t);
        }
        nav.openSection(DeviceSection.apps);
        await shot('apps');
        nav.setAppsView(AppsView.processes);
        await shot('processes');
        nav.openSection(DeviceSection.balance);
        await shot('balance');
        // Kişi, başlıkları ve süre verme (6.5.2).
        // Kişi ekleme (7.0.0).
        await t.ensureVisible(find.text('Kişi ekle'));
        await t.tap(find.text('Kişi ekle'));
        await settle(t);
        await t.enterText(find.byType(TextField).last, 'Ayşe');
        await t.tap(find.text('5-7'));
        await shot('balance_add');
        await t.tap(find.text('Vazgeç').last);
        await settle(t);
        await t.ensureVisible(find.text('cocuk').first);
        await t.tap(find.text('cocuk').first);
        await shot('balance_person');
        await t.ensureVisible(find.text('Başka süre ver'));
        await t.tap(find.text('Başka süre ver'));
        await settle(t);
        await t.tap(find.text('Özel süre'));
        await shot('balance_give');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        for (final (tab, name) in const [
          ('Süre ve saatler', 'balance_time'),
          ('Uygulamalar', 'balance_apps'),
          ('Görevler', 'balance_tasks'),
          ('Profil', 'balance_profile'),
        ]) {
          if (phone && name != 'balance_apps') {
            await t.ensureVisible(find.text('Diğer ayarlar').last);
            await t.tap(find.text('Diğer ayarlar').last);
            await settle(t);
            if (name == 'balance_time') await shot('balance_more');
          }
          await t.ensureVisible(find.text(tab).last);
          await t.tap(find.text(tab).last);
          await shot(name);
          if (name == 'balance_time') {
            // Silindirle süre seçimi (6.5.4).
            await t.ensureVisible(find.text('Değiştir').first);
            await t.tap(find.text('Değiştir').first);
            await shot('balance_limit');
            await t.tap(find.text('Süre'));
            await shot('balance_wheel');
            for (var i = 0; i < 2; i++) {
              await t.tap(find.text('İptal').last);
              await settle(t);
            }
          }
          if (phone) {
            for (var i = name == 'balance_apps' ? 1 : 0; i < 2; i++) {
              t.state<NavigatorState>(find.byType(Navigator).first).pop();
              await settle(t);
            }
          }
        }
        if (phone) {
          t.state<NavigatorState>(find.byType(Navigator).first).pop();
          await settle(t);
        } else {
          await t.tap(find.text('Genel ayarlar'));
          await shot('balance_general');
        }
        // Kendi hesabını başkasına vermek (6.6.3).
        await t.ensureVisible(find.text('yonetici').first);
        await t.tap(find.text('yonetici').first);
        await settle(t);
        if (!phone) await t.tap(find.text('Özet').last);
        await shot('balance_own');
        await t.ensureVisible(find.text('Bu hesabı başkası da kullanıyor'));
        await t.tap(find.text('Bu hesabı başkası da kullanıyor'));
        await settle(t);
        await t.tap(find.text('cocuk').last);
        await settle(t);
        await t.enterText(
          find.byKey(const Key('secretProof')),
          FakeElevation.password,
        );
        await t.tap(find.text('Aç').last);
        await shot('balance_lend');
        await t.ensureVisible(find.text('Birine ver'));
        await t.tap(find.text('Birine ver'));
        await shot('balance_who');
        await t.tap(find.text('cocuk').last);
        await shot('balance_lent');
        if (phone) {
          t.state<NavigatorState>(find.byType(Navigator).first).pop();
          await settle(t);
        }
        if (!phone) {
          nav.openDevice('tel', section: DeviceSection.notifications);
          await shot('notifications');
        }
        if (phone) {
          nav.openDevice('pc', section: DeviceSection.input);
          await shot('input');
          nav.openDevice('pc', section: DeviceSection.gamepad);
          await shot('gamepad');
          nav.closeDevice();
          final bt = btDeviceOf(t)..emit(btStates['hazır']!);
          await settle(t);
          unawaited(
            t
                .state<NavigatorState>(find.byType(Navigator).first)
                .push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BluetoothInputPage(),
                  ),
                ),
          );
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
        // Alt menünün sekmeleri (6.6.0).
        nav.openSettings(SettingsSection.thisDevice);
        await shot('this_device');
        nav.openDevice('pc', section: DeviceSection.files);
        await shot('files');
        nav.openPage(RcPage.transfers);
        await shot('transfers');
        nav.closeDevice();
        nav.openTab(RcTab.balance);
        await shot('balance_pick');
      });
    }
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final phone in [true, false]) {
      final where = phone ? 'phone' : 'pc';
      testWidgets('Güvenlik ağı $where ${mode.name}', (t) async {
        final nav = await pumpShell(
          t,
          phone: phone,
          size: phone ? const Size(390, 844) : const Size(1280, 800),
          prefs: AppPrefs(mode: mode),
          pendingPower: false,
          guard: true,
        );
        final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
        Future<void> shot(String page) async {
          await settle(t);
          await expectLater(
            find.byType(RcApp),
            matchesGoldenFile('images/${where}_guard${page}_${mode.name}.png'),
          );
        }

        nav.openDevice('pc', section: DeviceSection.networkGuard);
        await shot('');
        await t.tap(find.text('Süreli izin ver'));
        await shot('_pass');
        navigator.pop();
        await settle(t);
        await t.tap(find.text('Yönettiğiniz cihaz'));
        await shot('_device');
        navigator.pop();
        await settle(t);
        for (final (i, page) in const [
          '_sites',
          '_time',
          '_people',
          '_manage',
        ].indexed) {
          await openGuardTab(t, guardTabs[i]);
          await shot(page);
          if (phone) navigator.pop();
          await settle(t);
        }
        nav.openDevice('salon', section: DeviceSection.networkGuard);
        await shot('_off');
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
