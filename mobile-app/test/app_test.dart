import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_mobile/agent_channel_gateway.dart';
import 'package:rc_mobile/app.dart';
import 'package:rc_ui/rc_ui.dart';

class _Store implements PairedAgentStore {
  @override
  Future<List<PairedAgent>> load() async => [...agents];
  @override
  Future<void> save(List<PairedAgent> agents) async {}
  _Store([this.agents = const []]);
  final List<PairedAgent> agents;
  @override
  Future<String> clientId() async => 'c';
  @override
  Future<String?> clientName() async => null;
  @override
  Future<void> setClientName(String name) async {}
}

/// Bağlanamayan kapı: panelin uygulamada açıldığını hata ekranıyla gösterir.
class _OfflineGateway implements AgentGateway {
  @override
  Future<AgentSession> openBluetooth(PairedAgent a, int port) =>
      throw UnimplementedError();

  @override
  Future<bool> reachable(PairedAgent a) async => false;

  @override
  Future<AgentSession> open(PairedAgent a) async =>
      throw RcUnreachableException(a.host, a.port);
  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) => throw UnimplementedError();
  @override
  Future<PairedAgent> pairWithQr(String uri) => throw UnimplementedError();
}

const _pc = PairedAgent(
  deviceId: 'pc-1',
  name: 'Çalışma Masası PC',
  host: '192.168.1.20',
  port: 47800,
  fingerprint: 'aa',
  token: 't',
);

class _Discovery implements AgentDiscovery {
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(const []);
}

class _Agent implements AgentControl {
  var enabled = true;
  var accessibility = true;
  var screen = const ScreenShareSettings(
    keepSharing: false,
    autoConsent: false,
  );
  Object? failSave;
  final saved = <(bool?, bool?)>[];
  @override
  Future<ScreenShareSettings> screenSettings() async => screen;
  @override
  Future<ScreenShareSettings> setScreenSettings({
    bool? keepSharing,
    bool? autoConsent,
  }) async {
    saved.add((keepSharing, autoConsent));
    final f = failSave;
    if (f != null) throw f;
    return screen = ScreenShareSettings(
      keepSharing: keepSharing ?? screen.keepSharing,
      autoConsent: autoConsent ?? screen.autoConsent,
    );
  }

  var notify = const NotificationShareSettings(enabled: false, access: false);
  var apps = const [
    NotificationApp('com.posta', 'Posta'),
    NotificationApp('com.banka', 'Banka'),
  ];
  @override
  Future<NotificationShareSettings> notificationSettings() async => notify;
  @override
  Future<NotificationShareSettings> setNotificationSharing(bool on) async =>
      notify = NotificationShareSettings(
        enabled: on,
        access: notify.access,
        calls: notify.calls,
      );
  @override
  Future<void> setCallSharing(bool on) async =>
      notify = NotificationShareSettings(
        enabled: notify.enabled,
        access: notify.access,
        actions: notify.actions,
        calls: on,
      );
  @override
  Future<void> setCallActions(bool on) async =>
      notify = NotificationShareSettings(
        enabled: notify.enabled,
        access: notify.access,
        calls: notify.calls,
        callActions: on,
      );
  @override
  Future<void> setNotificationActions(bool on) async =>
      notify = NotificationShareSettings(
        enabled: notify.enabled,
        access: notify.access,
        actions: on,
      );
  @override
  Future<List<NotificationApp>> notificationApps() async => apps;
  @override
  Future<void> setNotificationMuted(String package, bool muted) async =>
      apps = [
        for (final a in apps)
          a.package == package
              ? NotificationApp(a.package, a.label, muted: muted)
              : a,
      ];

  var clipboard = true;
  @override
  Future<bool> clipboardAllowed() async => clipboard;
  @override
  Future<bool> setClipboardAllowed(bool allowed) async {
    final f = failSave;
    if (f != null) throw f;
    return clipboard = allowed;
  }

  var find = false;
  @override
  Future<bool> findAllowed() async => find;
  @override
  Future<bool> setFindAllowed(bool allowed) async => find = allowed;

  final status_ = StreamController<void>.broadcast();
  @override
  Future<AgentStatus> status() async =>
      AgentStatus(running: enabled, port: 47800, connections: enabled ? 1 : 0);
  @override
  Future<void> setEnabled(bool v) async {
    enabled = v;
    status_.add(null);
  }

  @override
  Future<Map<String, bool>> permissions() async => {
    'accessibility': accessibility,
    'allFiles': true,
    'notificationPolicy': false,
    'batteryOptimization': true,
    'notifications': false,
  };
  @override
  Future<void> openPermission(String name) async => opened.add(name);
  final opened = <String>[];
  final permissions_ = StreamController<void>.broadcast();
  @override
  Stream<void> get permissionsChanged => permissions_.stream;
  @override
  Stream<void> get statusChanged => status_.stream;
}

class _Admin implements AdminGateway {
  @override
  Stream<RcEvent> get events => const Stream.empty();
  @override
  Future<PairingOffer> startPairing({Duration? guest}) =>
      throw UnimplementedError();
  @override
  Future<void> cancelPairing() async {}
  @override
  Future<void> decide(bool approve) async {}
  @override
  Future<List<PairedClient>> listDevices() async => const [];
  @override
  Future<void> revoke(String clientId) async {}
  @override
  Future<AgentSettings?> settings() async => null;
  @override
  Future<AgentSettings> setElevationMethod(ElevationMethod m) =>
      throw UnimplementedError();
  @override
  Future<AgentSettings> setAllowHiddenIndicator(bool allow) =>
      throw UnimplementedError();
  @override
  Future<AgentSettings> setAllowSas(bool allow) => throw UnimplementedError();
  @override
  Future<AgentSettings> setAllowClipboard(bool allow) =>
      throw UnimplementedError();
  @override
  Future<AgentSettings> setAllowBluetooth(bool allow) =>
      throw UnimplementedError();
  @override
  Future<AgentSettings> setAllowAudio(bool allow) => throw UnimplementedError();
  @override
  Future<AgentSettings> setAllowDirectCall(bool allow) =>
      throw UnimplementedError();
}

void main() {
  testWidgets('kayıtlı mod ve tema ilk karede uygulanır', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          initialAppPrefsProvider.overrideWithValue(
            const AppPrefs(mode: ThemeMode.dark, theme: RcThemeId.forest),
          ),
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
        ],
        child: const RcMobileApp(),
      ),
    );
    expect(
      t.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(
      Theme.of(t.element(find.byType(Scaffold).first)).scaffoldBackgroundColor,
      rcPalette(RcThemeId.forest, Brightness.dark).ground,
    );
  });

  testWidgets('app opens devices screen inside ProviderScope', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
        ],
        child: const RcMobileApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.widgetWithText(PageFrame, 'Cihazlar'), findsOneWidget);
    expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
    // Mobilde QR tarama sunulur.
    await t.tap(find.byTooltip('Cihaz ekle'));
    await t.pumpAndSettle();
    expect(find.text('QR kodu tara'), findsOneWidget);
  });

  testWidgets('eşleşmiş cihaza dokununca panel açılır', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store([_pc])),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
          agentGatewayProvider.overrideWithValue(_OfflineGateway()),
        ],
        child: const RcMobileApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Çalışma Masası PC'));
    await t.pumpAndSettle();
    expect(find.byType(DevicePage), findsOneWidget);
    expect(find.textContaining('Cihaza ulaşılamadı'), findsOneWidget);
    expect(find.text('Yeniden bağlan'), findsOneWidget);
  });

  testWidgets(
    'Bu cihaz: durum ve eşleştirme; anahtar ve izinler erişim ayarlarında',
    (t) async {
      final agent = _Agent();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            pairedAgentStoreProvider.overrideWithValue(_Store()),
            agentDiscoveryProvider.overrideWithValue(_Discovery()),
            agentControlProvider.overrideWithValue(agent),
            adminGatewayProvider.overrideWith((ref) async => _Admin()),
          ],
          child: const RcMobileApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(PhoneBar),
          matching: find.text('Ayarlar'),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Bu cihaz'));
      await t.pumpAndSettle();
      expect(find.text('Açık · 1 bağlı cihaz'), findsOneWidget);
      expect(find.text('Yeni cihaz eşleştir'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);

      await t.tap(find.text('Erişim ayarları'));
      await t.pumpAndSettle();
      expect(find.text('Bu telefonu uzaktan kontrole aç'), findsOneWidget);
      expect(find.text('Açık · 1 bağlı cihaz'), findsOneWidget);
      expect(find.text('3/5 izin verildi'), findsOneWidget);
      await t.tap(find.byType(Switch).first);
      await t.pumpAndSettle();
      expect(agent.enabled, isFalse);
      expect(find.text('Kapalı'), findsOneWidget);
      // PC'ye özgü satırlar yok.
      expect(find.text('Yönetici kontrolü onayı'), findsNothing);

      await t.tap(find.text('İzinler'));
      await t.pumpAndSettle();
      expect(find.text('Rahatsız Etmeyin erişimi'), findsOneWidget);
    },
  );

  Future<void> openAccess(WidgetTester t, _Agent agent) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
          agentControlProvider.overrideWithValue(agent),
          adminGatewayProvider.overrideWith((ref) async => _Admin()),
        ],
        child: const RcMobileApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(PhoneBar),
        matching: find.text('Ayarlar'),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Bu cihaz'));
    await t.pumpAndSettle();
    await t.tap(find.text('Erişim ayarları'));
    await t.pumpAndSettle();
  }

  SwitchRow tile(WidgetTester t, String title) => t.widget(
    find.ancestor(of: find.text(title), matching: find.byType(SwitchRow)),
  );

  testWidgets('ekran paylaşımı ayarları varsayılan kapalı ve değişir', (
    t,
  ) async {
    final agent = _Agent();
    await openAccess(t, agent);
    const keep = 'Ekran paylaşımını açık tut';
    const auto = 'Ekran kaydı onayını otomatik ver';
    await t.scrollUntilVisible(
      find.text(auto),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tile(t, keep).value, isFalse);
    expect(tile(t, auto).value, isFalse);
    await t.ensureVisible(find.text(keep));
    await t.pumpAndSettle();
    await t.tap(find.text(keep));
    await t.pumpAndSettle();
    expect(agent.saved, [(true, null)]);
    expect(tile(t, keep).value, isTrue);
    await t.ensureVisible(find.text(auto));
    await t.pumpAndSettle();
    await t.tap(find.text(auto));
    await t.pumpAndSettle();
    expect(agent.saved.last, (null, true));
    expect(tile(t, auto).value, isTrue);
  });

  testWidgets('ekran paylaşımı ayarı kaydedilemezse geri döner', (t) async {
    final agent = _Agent()
      ..failSave = const RcRemoteException('internal', 'disk dolu');
    await openAccess(t, agent);
    const keep = 'Ekran paylaşımını açık tut';
    await t.scrollUntilVisible(
      find.text(keep),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await t.ensureVisible(find.text(keep));
    await t.pumpAndSettle();
    await t.tap(find.text(keep));
    await t.pumpAndSettle();
    expect(tile(t, keep).value, isFalse);
    expect(find.textContaining('Ayar kaydedilemedi'), findsOneWidget);
  });

  testWidgets('Telefonumu bul kapalı gelir ve açılır', (t) async {
    final agent = _Agent();
    await openAccess(t, agent);
    const title = 'Telefonumu bul';
    expect(tile(t, title).value, isFalse);
    await t.ensureVisible(find.text(title));
    await t.pumpAndSettle();
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(agent.find, isTrue);
    expect(tile(t, title).value, isTrue);
  });

  testWidgets('pano paylaşımı açık gelir ve kapatılır', (t) async {
    final agent = _Agent();
    await openAccess(t, agent);
    const title = 'Pano paylaşımı';
    expect(tile(t, title).value, isTrue);
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(agent.clipboard, isFalse);
    expect(tile(t, title).value, isFalse);
    agent.failSave = const RcRemoteException('internal', 'disk dolu');
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(tile(t, title).value, isFalse);
    expect(find.textContaining('Ayar kaydedilemedi'), findsOneWidget);
  });

  testWidgets('bildirim paylaşımı kapalı gelir; açılınca erişim istenir', (
    t,
  ) async {
    final agent = _Agent();
    await openAccess(t, agent);
    const title = 'Bildirim paylaşımı';
    const need = 'Android bildirim erişimi gerekli';
    const apps = 'Bildirimi gönderilen uygulamalar';
    expect(tile(t, title).value, isFalse);
    expect(find.text(need), findsNothing);
    expect(find.text(apps), findsNothing);
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(agent.notify.enabled, isTrue);
    expect(find.text(need), findsOneWidget);
    final give = find.bySemanticsLabel('$need: Ver');
    await t.ensureVisible(give);
    await t.pumpAndSettle();
    await t.tap(give);
    expect(agent.opened, ['notificationAccess']);
    // İzin ekranından dönüldü.
    agent.notify = const NotificationShareSettings(enabled: true, access: true);
    agent.permissions_.add(null);
    await t.pumpAndSettle();
    expect(find.text(need), findsNothing);

    await t.ensureVisible(find.text(apps));
    await t.pumpAndSettle();
    await t.tap(find.text(apps));
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(find.text('Banka')).dy,
      lessThan(t.getTopLeft(find.text('Posta')).dy),
    );
    await t.enterText(find.byType(TextField), 'BANK');
    await t.pumpAndSettle();
    expect(find.text('Posta'), findsNothing);
    await t.tap(find.text('Banka'));
    await t.pumpAndSettle();
    expect(agent.apps.firstWhere((a) => a.label == 'Banka').muted, isTrue);
    expect(tile(t, 'Banka').value, isFalse);
  });

  testWidgets('gelen arama paylaşımı kapalı gelir, bildirimden bağımsızdır', (
    t,
  ) async {
    final agent = _Agent();
    await openAccess(t, agent);
    const title = 'Gelen aramaları paylaş';
    await t.ensureVisible(find.text(title));
    await t.pumpAndSettle();
    expect(tile(t, title).value, isFalse);
    await t.tap(find.text(title));
    await t.pumpAndSettle();
    expect(agent.notify.calls, isTrue);
    expect(agent.notify.enabled, isFalse);
    expect(tile(t, title).value, isTrue);
    expect(find.text('Android bildirim erişimi gerekli'), findsOneWidget);
    expect(find.text('Bildirimi gönderilen uygulamalar'), findsNothing);
  });

  testWidgets('erişilebilirlik kapalıyken otomatik onay devre dışı', (t) async {
    final agent = _Agent()..accessibility = false;
    await openAccess(t, agent);
    const auto = 'Ekran kaydı onayını otomatik ver';
    await t.scrollUntilVisible(
      find.text(auto),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tile(t, auto).onChanged, isNull);
    expect(find.text('Erişilebilirlik izni kapalı'), findsOneWidget);
    expect(tile(t, 'Ekran paylaşımını açık tut').onChanged, isNotNull);
  });

  test('manifest declares INTERNET in main', () {
    final m = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(m, contains('android.permission.INTERNET'));
    expect(m, contains('android.permission.CAMERA'));
    expect(
      m,
      contains(
        'android:foregroundServiceType="connectedDevice|mediaProjection"',
      ),
    );
    expect(
      m,
      contains('android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION'),
    );
    expect(
      m,
      contains('android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE'),
    );
    expect(m, contains('android.permission.BIND_ACCESSIBILITY_SERVICE'));
    expect(m, contains('android.intent.action.BOOT_COMPLETED'));
  });

  test('QR sonucu yalnız rcontrol:// kodlarını kabul eder', () {
    expect(isPairingQr('rcontrol://pair?v=1'), isTrue);
    expect(isPairingQr('https://ornek.com'), isFalse);
    expect(isPairingQr(null), isFalse);
  });
}
