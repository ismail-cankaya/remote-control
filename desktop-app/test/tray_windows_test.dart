import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/app.dart';
import 'package:rc_desktop/tray_windows.dart';
import 'package:rc_ui/rc_ui.dart';

class _Prefs implements AppPrefsStore {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String json) async {}
}

class _Admin implements AdminGateway, ElevationGateway {
  var language = 'tr';
  final sent = <String>[];
  AgentSettings get _now => AgentSettings(
    elevationMethod: ElevationMethod.password,
    language: language,
  );
  @override
  Stream<RcEvent> get events => const Stream.empty();
  @override
  Future<AgentSettings?> settings() async => _now;
  @override
  Future<AgentSettings> setLanguage(String l) async {
    sent.add(l);
    language = l;
    return _now;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rc/tray');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<(String, Object?)> calls;
  late WindowsTray tray;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add((c.method, c.arguments));
      return c.method == 'autoStart' ? true : null;
    });
    tray = WindowsTray();
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> fromNative(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  test('çağrılar kanala gider', () async {
    await tray.setActive(true);
    await tray.notify(title: 'Sohbet', body: 'Selam', tag: 'tel-1');
    await tray.clear('tel-1');
    expect(await tray.autoStart(), isTrue);
    await tray.setAutoStart(false);
    expect(calls.map((c) => c.$1), [
      'setActive',
      'notify',
      'clear',
      'autoStart',
      'setAutoStart',
    ]);
    expect(calls[0].$2, {'on': true});
    expect(calls[1].$2, {'title': 'Sohbet', 'body': 'Selam', 'tag': 'tel-1'});
    expect(calls[2].$2, {'tag': 'tel-1'});
    expect(calls[4].$2, {'on': false});
  });

  test(
    'kişiler menüye sırayla kimlik ve ad olarak gider, seçilen döner',
    () async {
      final picked = <String>[];
      tray.giveRequests.listen(picked.add);
      await tray.setStatus(
        null,
        child: false,
        people: const [
          (id: 'child:1', name: 'Ada'),
          (id: 'child:2', name: 'Efe'),
        ],
      );
      expect(calls.single.$2, {
        'text': '',
        'ask': false,
        'child': false,
        'people': ['child:1', 'Ada', 'child:2', 'Efe'],
      });
      await fromNative('give', 'child:2');
      await pumpEventQueue();
      expect(picked, ['child:2']);
    },
  );

  test('dil tepsiye ve servise her değişiklikte bir kez gider', () async {
    final admin = _Admin();
    final c = ProviderContainer(
      overrides: [
        appPrefsStoreProvider.overrideWithValue(_Prefs()),
        adminGatewayProvider.overrideWith((_) => admin),
        desktopTrayProvider.overrideWith((_) => tray),
        languageSyncProvider.overrideWith(syncDesktopLanguage),
      ],
    );
    addTearDown(c.dispose);
    c.listen(languageSyncProvider, (_, _) {});
    await pumpEventQueue();
    expect(admin.sent, isEmpty, reason: 'servis zaten Türkçe');
    c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(language: AppLanguage.en));
    await pumpEventQueue();
    expect(admin.sent, ['en']);
    // Başka bir Windows kullanıcısı değiştirince geri alınmaz.
    admin.language = 'tr';
    c.invalidate(agentSettingsProvider);
    await pumpEventQueue();
    expect(admin.sent, ['en']);
    expect(
      [
        for (final x in calls)
          if (x.$1 == 'setLanguage') x.$2,
      ],
      [
        {'language': 'tr'},
        {'language': 'en'},
      ],
    );
  });

  test('tıklama ve gizlenme akışları', () async {
    final click = tray.clicks.first;
    final hidden = tray.hidden.first;
    await fromNative('clicked', 'tel-1');
    await fromNative('hidden', '');
    expect(await click, 'tel-1');
    await hidden;
  });
}
