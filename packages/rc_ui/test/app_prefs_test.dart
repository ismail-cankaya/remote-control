import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

const _full = AppPrefs(
  mode: ThemeMode.dark,
  theme: RcThemeId.forest,
  startPage: StartPage.lastDevice,
  lastDeviceId: 'pc-1',
  fileSort: FileSort.date,
  downloadDir: r'D:\İnenler',
  autoReconnect: false,
  discovery: false,
  askOnMobileData: false,
  quality: ScreenQuality.high,
  deviceQuality: {'pc-1': ScreenQuality.low},
  startFullscreen: true,
  showStats: false,
  touchMode: TouchMode.touchpad,
  sideMenuOpen: false,
);

class _Reader implements AppPrefsStore {
  _Reader(this.f);
  final Future<String?> Function() f;
  @override
  Future<String?> read() => f();
  @override
  Future<void> write(String json) async {}
}

void main() {
  group('JSON', () {
    test('her alan gidiş-dönüşte korunur', () {
      final j = jsonDecode(jsonEncode(_full.toJson())) as Map;
      final back = AppPrefs.fromJson(j).toJson();
      expect(back, _full.toJson());
      final d = const AppPrefs().toJson();
      for (final k in back.keys) {
        expect(
          back[k],
          isNot(d[k]),
          reason: '$k varsayılandan farklı denenmeli',
        );
      }
    });

    test('bilinmeyen anahtar yok sayılır', () {
      expect(AppPrefs.fromJson({'yeni': 1}), const AppPrefs());
    });

    test('tek alan bozuksa yalnız o varsayılana döner', () {
      for (final k in _full.toJson().keys) {
        final j = {..._full.toJson(), k: 42};
        final got = AppPrefs.fromJson(j).toJson();
        final want = {..._full.toJson()}..remove(k);
        if (const AppPrefs().toJson()[k] case final v?) want[k] = v;
        expect(got, want, reason: k);
      }
    });

    test('bozuk cihaz kalitesi atlanır', () {
      expect(
        AppPrefs.fromJson({
          'deviceQuality': {'a': 'high', 'b': 'ultra', 'c': 3},
        }).deviceQuality,
        {'a': ScreenQuality.high},
      );
    });
  });

  group('loadAppPrefs', () {
    test('kayıt okunur', () async {
      final p = await loadAppPrefs(FakePrefsStore(jsonEncode(_full.toJson())));
      expect(p, _full);
    });
    for (final (name, f) in <(String, Future<String?> Function())>[
      ('kayıt yok', () async => null),
      ('bozuk JSON', () async => '{bozuk'),
      ('liste', () async => '[]'),
      ('depo hatası', () async => throw StateError('x')),
      ('anında hata', () => throw StateError('x')),
    ]) {
      test('$name → varsayılan', () async {
        expect(await loadAppPrefs(_Reader(f)), const AppPrefs());
      });
    }
    testWidgets('depo yanıt vermiyorsa 2 sn sonra varsayılan', (t) async {
      AppPrefs? got;
      unawaited(
        loadAppPrefs(_Reader(() => Completer<String?>().future))
            .then((p) => got = p),
      );
      await t.pump(const Duration(milliseconds: 1900));
      expect(got, isNull);
      await t.pump(const Duration(milliseconds: 200));
      expect(got, const AppPrefs());
    });
  });

  group('change', () {
    (ProviderContainer, FakePrefsStore) make() {
      final store = FakePrefsStore();
      final c = ProviderContainer(
        overrides: [appPrefsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      return (c, store);
    }

    test('durum hemen değişir, sonra yazılır', () async {
      final (c, store) = make();
      final f = c
          .read(appPrefsProvider.notifier)
          .change((p) => p.copyWith(theme: RcThemeId.night));
      expect(c.read(appPrefsProvider).theme, RcThemeId.night);
      await f;
      expect(store.last.theme, RcThemeId.night);
    });

    test('yazılamazsa eski değere döner ve hata ulaşır', () async {
      final (c, store) = make();
      store.writeError = StateError('dolu');
      final f = c
          .read(appPrefsProvider.notifier)
          .change((p) => p.copyWith(theme: RcThemeId.night));
      await expectLater(f, throwsStateError);
      expect(c.read(appPrefsProvider), const AppPrefs());
    });

    test('art arda iki değişiklik sırayla yazılır', () async {
      final (c, store) = make();
      final n = c.read(appPrefsProvider.notifier);
      await Future.wait([
        n.change((p) => p.copyWith(theme: RcThemeId.night)),
        n.change((p) => p.copyWith(discovery: false)),
      ]);
      expect(store.writes, hasLength(2));
      expect(store.last.theme, RcThemeId.night);
      expect(store.last.discovery, isFalse);
    });

    test('ilk yazma başarısızsa yalnız o değişiklik geri alınır', () async {
      final (c, store) = make();
      final n = c.read(appPrefsProvider.notifier);
      store
        ..writeError = StateError('x')
        ..gate = Completer();
      final a = n.change((p) => p.copyWith(theme: RcThemeId.night));
      final failed = expectLater(a, throwsStateError);
      final b = n.change((p) => p.copyWith(discovery: false));
      await Future<void>.delayed(Duration.zero);
      store.gate!.complete();
      await failed;
      store.writeError = null;
      await b;
      expect(c.read(appPrefsProvider).theme, RcThemeId.classic);
      expect(c.read(appPrefsProvider).discovery, isFalse);
      expect(store.last, c.read(appPrefsProvider));
    });
  });
}
