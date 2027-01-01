import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

final _full = AppPrefs(
  mode: ThemeMode.dark,
  theme: RcThemeId.forest,
  guideSeen: false,
  startPage: StartPage.lastDevice,
  lastDeviceId: 'pc-1',
  fileSort: FileSort.date,
  downloadDir: r'D:\İnenler',
  autoReconnect: false,
  discovery: false,
  askOnMobileData: false,
  quality: ScreenQuality.high,
  pinnedApps: {
    'pc-1': ['steam:570', 'start:Word'],
  },
  clipboardOff: {'x'},
  shortcuts: {
    'pc-1': [
      ShortcutPage([ActionShortcut(ShortcutAction.lock)]),
    ],
  },
  mirrorDevices: {'tel-1'},
  clipboardImages: {'pc-3'},
  hideNotificationContent: true,
  deviceQuality: {'pc-1': ScreenQuality.low},
  startFullscreen: true,
  screenLastFrame: false,
  showStats: false,
  showKeysBar: false,
  touchMode: TouchMode.touchpad,
  zoomFollowPad: false,
  zoomFollowDirect: true,
  sideMenuOpen: false,
  padLayouts: [
    PadLayout.preset(PadProfile.race).copyWith(id: 'k1', name: 'Ralli'),
  ],
  padLayoutId: 'k1',
  padVibration: false,
  btKeyLayout: BtKeyLayout.usEnglish,
  btHost: 'AA:BB',
  language: AppLanguage.en,
  btBackground: true,
  updateCheck: false,
  pcAudioDelay: PcAudioDelay.smooth,
  pcAudioLow: true,
  presentationMinutes: 20,
  backupFolders: {'pc': r'D:\Yedek'},
  backupVideos: true,
  callDevices: {'tel'},
  callsOff: {'tel2'},
  cameraEverywhere: true,
  callCamera: 'cam-1',
  approveBy: ApproveBy.fingerprint,
  quickKeys: const QuickKeys(count: 6).moved(0, 3),
  auditMarks: {'pc-1': AuditMark(5, '2026-12-24T10:05:00Z', 'ab')},
  outbox: {
    'device:pc-1': [OutgoingMessage('k1', 'merhaba')],
  },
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
    test('kayıt yok → varsayılan, rehber görülmemiş', () async {
      expect(
        await loadAppPrefs(_Reader(() async => null)),
        const AppPrefs(guideSeen: false),
      );
    });
    for (final (name, f) in <(String, Future<String?> Function())>[
      ('bozuk JSON', () async => '{bozuk'),
      ('liste', () async => '[]'),
    ]) {
      test('$name → varsayılan', () async {
        expect(await loadAppPrefs(_Reader(f)), const AppPrefs());
      });
    }
    for (final (name, f) in <(String, Future<String?> Function())>[
      ('depo hatası', () async => throw StateError('x')),
      ('anında hata', () => throw StateError('x')),
    ]) {
      test('$name → okunamadı', () async {
        expect(await loadAppPrefs(_Reader(f)), isNull);
      });
    }
    testWidgets('depo yanıt vermiyorsa 2 sn sonra okunamadı', (t) async {
      AppPrefs? got = _full;
      unawaited(
        loadAppPrefs(_Reader(() => Completer<String?>().future))
            .then((p) => got = p),
      );
      await t.pump(const Duration(milliseconds: 1900));
      expect(got, _full);
      await t.pump(const Duration(milliseconds: 200));
      expect(got, isNull);
    });
  });

  group('açılışta okunamayan kayıt', () {
    (ProviderContainer, FakePrefsStore) make(FakePrefsStore store) {
      final c = ProviderContainer(
        overrides: [
          initialAppPrefsProvider.overrideWithValue(null),
          appPrefsStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(c.dispose);
      return (c, store);
    }

    test('geç gelen kayıt uygulanır; ilk değişiklik onu silmez', () async {
      final (c, store) = make(FakePrefsStore(jsonEncode(_full.toJson())));
      expect(c.read(appPrefsProvider), const AppPrefs());
      await c
          .read(appPrefsProvider.notifier)
          .change((p) => p.copyWith(lastDeviceId: () => 'yeni'));
      final want = _full.copyWith(lastDeviceId: () => 'yeni');
      expect(store.last, want);
      expect(c.read(appPrefsProvider), want);
    });

    test('kayıt hiç açılamıyorsa yeni kayıt yazılır', () async {
      final (c, store) = make(_BrokenRead());
      await c
          .read(appPrefsProvider.notifier)
          .change((p) => p.copyWith(theme: RcThemeId.night));
      expect(store.last.theme, RcThemeId.night);
    });

    testWidgets('depo hiç yanıt vermiyorsa üzerine yazılmaz', (t) async {
      final (c, store) = make(_HungRead());
      Object? error;
      unawaited(
        c
            .read(appPrefsProvider.notifier)
            .change((p) => p.copyWith(theme: RcThemeId.night))
            .then<void>((_) {}, onError: (Object e) => error = e),
      );
      await t.pump(const Duration(seconds: 11));
      await t.pump(const Duration(seconds: 11));
      expect(error, isA<TimeoutException>());
      expect(store.writes, isEmpty);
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

class _BrokenRead extends FakePrefsStore {
  @override
  Future<String?> read() async => throw StateError('anahtar yok');
}

class _HungRead extends FakePrefsStore {
  @override
  Future<String?> read() => Completer<String?>().future;
}
