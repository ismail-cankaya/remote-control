import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/settings/home_shortcut_settings.dart';

import 'fakes.dart';

class _Shortcuts implements HomeShortcuts {
  String? id;
  final synced = <List<String>>[];
  late void Function(HomeShortcutOpen) open;

  @override
  Future<String?> target() async => id;
  @override
  Future<void> choose(PairedAgent? agent, ClientIdentity me) async =>
      id = agent?.deviceId;
  @override
  Future<void> sync(List<PairedAgent> agents) async =>
      synced.add([for (final a in agents) a.deviceId]);
  @override
  void listen(void Function(HomeShortcutOpen) onOpen) => open = onOpen;
}

void main() {
  late _Shortcuts shortcuts;
  setUp(() => shortcuts = _Shortcuts());

  Future<void> pumpSettings(WidgetTester t, {bool phone = true}) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          if (phone) homeShortcutsProvider.overrideWithValue(shortcuts),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
        ],
        child: RcApp(
          home: Scaffold(
            body: ListView(children: [HomeShortcutSettings(agent('pc'))]),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('bilgisayar seçilir ve seçimi kaldırılır', (t) async {
    await pumpSettings(t);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(shortcuts.id, 'pc');
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(shortcuts.id, isNull);
  });

  testWidgets('masaüstünde görünmez', (t) async {
    await pumpSettings(t, phone: false);
    expect(find.byType(SwitchRow), findsNothing);
  });

  Future<ProviderContainer> pumpShell(
    WidgetTester t,
    List<PairedAgent> agents,
  ) async {
    t.view.physicalSize = const Size(400, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          homeShortcutsProvider.overrideWithValue(shortcuts),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          initialAppPrefsProvider.overrideWithValue(
            AppPrefs(clipboardOff: {for (final a in agents) a.deviceId}),
          ),
          pairedAgentStoreProvider.overrideWithValue(FakeStore(agents)),
          agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
          agentGatewayProvider.overrideWithValue(
            FakeGateway(
              sessions: [
                FakeAgentSession(capabilities: caps(extra: {Cap.inputSend})),
              ],
            ),
          ),
          localClipboardProvider.overrideWithValue(FakeLocalClipboard()),
        ],
        child: const RcApp(
          home: PhoneShell(
            thisDevice: Text('bu cihaz sayfası'),
            settings: SettingsPage(wide: false),
          ),
        ),
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(t.element(find.byType(PhoneShell)));
  }

  testWidgets('fare kısayolu üstteki sayfayı kapatıp fare ekranını açar', (
    t,
  ) async {
    final c = await pumpShell(t, [agent('a'), agent('b')]);
    expect(shortcuts.synced.last, ['a', 'b']);
    Navigator.of(t.element(find.byType(PhoneShell)))
        .push(MaterialPageRoute<void>(builder: (_) => const Text('üstteki')));
    await settle(t);
    shortcuts.open((input: true, deviceId: 'b'));
    await settle(t);
    expect(find.text('üstteki'), findsNothing);
    final n = c.read(navProvider);
    expect((n.deviceId, n.section), ('b', DeviceSection.input));
  });

  testWidgets('bilgisayar seçilmemişse ya da silinmişse ayarı açılır', (
    t,
  ) async {
    final c = await pumpShell(t, [agent('a')]);
    shortcuts.open((input: false, deviceId: null));
    await settle(t);
    expect(c.read(navProvider).settings, SettingsSection.devices);
    expect(c.read(navProvider).settingsDeviceId, 'a');
    c.read(navProvider.notifier).openPage(RcPage.devices);
    shortcuts.open((input: true, deviceId: null));
    await settle(t);
    expect(c.read(navProvider).settingsDeviceId, 'a');
  });

  testWidgets('eşleşmiş bilgisayar yoksa Cihazlar açılır', (t) async {
    final c = await pumpShell(t, []);
    c.read(navProvider.notifier).openPage(RcPage.transfers);
    shortcuts.open((input: false, deviceId: null));
    await settle(t);
    expect(c.read(navProvider).page, RcPage.devices);
  });

  testWidgets('kanal: kimlik gider, bekleyen açılış bir kez alınır', (t) async {
    const channel = MethodChannel('rc/homeShortcuts');
    final calls = <MethodCall>[];
    Map<String, Object?>? pending = {'page': 'input', 'deviceId': 'a'};
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      if (c.method != 'take') return null;
      final p = pending;
      pending = null;
      return p;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const s = ChannelHomeShortcuts();
    final opened = <HomeShortcutOpen>[];
    s.listen(opened.add);
    await t.pump();
    expect(opened, [(input: true, deviceId: 'a')]);
    pending = {'page': 'settings', 'deviceId': null};
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('opened')),
      (_) {},
    );
    expect(opened.last, (input: false, deviceId: null));
    await s.choose(
      agent('a'),
      const ClientIdentity(
        clientId: 'c1',
        name: 'Telefon',
        platform: 'android',
        appVersion: '2.1.0',
      ),
    );
    final args = calls.last.arguments as Map;
    expect(args['deviceId'], 'a');
    expect(args['clientId'], 'c1');
    expect(args, contains('token'));
    await s.choose(
      null,
      const ClientIdentity(
        clientId: 'c1',
        name: 'Telefon',
        platform: 'android',
        appVersion: '2.1.0',
      ),
    );
    expect(calls.last.arguments, isNull);
  });
}
