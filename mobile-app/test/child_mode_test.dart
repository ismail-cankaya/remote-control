import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_mobile/agent_channel_gateway.dart';
import 'package:rc_mobile/child_mode.dart';
import 'package:rc_ui/rc_ui.dart';

class _Agent implements AgentControl {
  @override
  Stream<void> get permissionsChanged => const Stream.empty();
  @override
  Future<List<NotificationApp>> notificationApps() async => const [
    NotificationApp('oyun', 'Bulmaca'),
    NotificationApp('video', 'Video'),
    NotificationApp('com.android.settings', 'Ayarlar'),
  ];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Child implements ChildModeControl {
  var apps = <String>{};
  var minutes = 0;
  var biometric = false;
  String? password;
  var access = true;
  var started = 0;

  @override
  Future<ChildModeSettings> get() async => ChildModeSettings(
    apps: apps,
    minutes: minutes,
    biometric: biometric,
    password: password != null,
    finger: true,
    access: access,
  );
  @override
  Future<void> set({
    required Set<String> apps,
    required int minutes,
    required bool biometric,
  }) async {
    this.apps = apps;
    this.minutes = minutes;
    this.biometric = biometric;
  }

  @override
  Future<String?> setPassword(String p, {String? old}) async {
    password = p;
    return null;
  }

  @override
  Future<String?> setRemote(bool on, {String? password}) async => null;
  @override
  Future<String?> start() async {
    if (password == null) return 'password';
    if (apps.isEmpty) return 'apps';
    started++;
    return null;
  }
}

void main() {
  Future<void> pump(WidgetTester t, _Child c) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          agentControlProvider.overrideWithValue(_Agent()),
          childModePhoneProvider.overrideWithValue(
            RcChildModePhone(_Agent(), control: c),
          ),
        ],
        child: const RcApp(home: ChildModePage()),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('parola, uygulama ve başlatma', (t) async {
    final c = _Child();
    await pump(t, c);
    await t.tap(find.text('Çocuk modunu başlat'));
    await t.pumpAndSettle();
    expect(find.text('Önce çocuk modu parolası belirleyin'), findsOneWidget);
    expect(c.started, 0);

    await t.tap(find.text('Çocuk modu parolası'));
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    await t.enterText(fields.first, '1234');
    await t.enterText(fields.last, '1235');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Parolalar aynı değil'), findsOneWidget);
    expect(c.password, isNull);
    await t.enterText(fields.last, '1234');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(c.password, '1234');

    await t.tap(find.text('İzinli uygulamalar'));
    await t.pumpAndSettle();
    expect(find.text('Ayarlar'), findsNothing);
    await t.tap(find.text('Bulmaca'));
    await t.pumpAndSettle();
    expect(c.apps, {'oyun'});
    await t.tap(find.byTooltip('Geri'));
    await t.pumpAndSettle();
    expect(find.text('1 uygulama'), findsOneWidget);
    await t.tap(find.text('Çocuk modunu başlat'));
    await t.pumpAndSettle();
    expect(c.started, 1);
  });

  testWidgets('erişilebilirlik izni yoksa söylenir', (t) async {
    await pump(t, _Child()..access = false);
    expect(find.text('Erişilebilirlik izni gerekiyor'), findsOneWidget);
    expect(find.text('Ver'), findsOneWidget);
  });
}
