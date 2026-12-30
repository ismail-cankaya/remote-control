import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

Capabilities withScreen(Capabilities c, {bool control = false}) => Capabilities(
  states: {
    ...c.states,
    Cap.screenView: CapabilityState.available,
    if (control) Cap.screenControl: CapabilityState.available,
  },
  sessionActive: c.sessionActive,
  user: c.user,
  permissions: c.permissions,
);

void main() {
  final a = agent('pc-1');

  Future<FakeAgentSession> open(
    WidgetTester t,
    FakeAgentSession s, {
    DeviceSection section = DeviceSection.overview,
  }) async {
    tall(t);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: section),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
      ),
    );
    await settle(t);
    return s;
  }

  RcBox box(WidgetTester t, String title) =>
      t.widget<RcBox>(find.widgetWithText(RcBox, title));

  testWidgets('Windows: Ekran kutusu ve dört kutu', (t) async {
    await open(t, FakeAgentSession(capabilities: withScreen(caps())));
    expect(find.byType(ScreenHero), findsOneWidget);
    expect(find.text('2 monitör · Orta kalite'), findsOneWidget);
    expect(
      [for (final b in t.widgetList<RcBox>(find.byType(RcBox))) b.title],
      ['Uygulamalar', 'Dosyalar', 'Ses ve medya', 'Güç'],
    );
    await t.tap(find.text('Ekranı aç'));
    await settle(t);
    expect(find.text('Yayını başlat'), findsOneWidget);
  });

  testWidgets('Android: Telefon tuşları var, Uygulamalar ve Güç yok', (
    t,
  ) async {
    await open(
      t,
      FakeAgentSession(info: androidInfo, capabilities: androidCaps()),
    );
    expect(find.byType(ScreenHero), findsNothing);
    expect(
      [for (final b in t.widgetList<RcBox>(find.byType(RcBox))) b.title],
      ['Dosyalar', 'Telefon tuşları', 'Ses ve medya', 'Telefonumu bul'],
    );
  });

  testWidgets('izin verilmemiş bölüm nedeniyle pasif', (t) async {
    await open(
      t,
      FakeAgentSession(
        info: androidInfo,
        capabilities: androidCaps(allFiles: false),
      ),
    );
    expect(box(t, 'Dosyalar').disabledReason, 'Telefonda izin verilmedi');
    await t.tap(find.text('Dosyalar'));
    await settle(t);
    expect(find.byType(PhoneOverview), findsOneWidget);
  });

  testWidgets('kısayolla açılan bölüm kullanılamıyorsa nedeni yazar', (
    t,
  ) async {
    await open(
      t,
      FakeAgentSession(
        info: androidInfo,
        capabilities: androidCaps(allFiles: false),
      ),
      section: DeviceSection.files,
    );
    expect(find.text('Telefonda izin verilmedi'), findsOneWidget);
  });

  testWidgets('sekmesi olan bölüm desteklenmiyorsa nedeni yazar', (t) async {
    await open(
      t,
      FakeAgentSession(capabilities: caps(except: {Cap.fsRead})),
      section: DeviceSection.files,
    );
    expect(find.text('Bu cihazda dosyalara bakılamıyor.'), findsOneWidget);
  });

  testWidgets('desteklenmeyen bölüm kısayolu Genel bakış açar', (t) async {
    await open(
      t,
      FakeAgentSession(capabilities: caps(except: {Cap.inputKeys})),
      section: DeviceSection.presentation,
    );
    expect(find.byType(PhoneOverview), findsOneWidget);
  });

  testWidgets('bekleyen kapatma Genel bakış\'ta da görünür', (t) async {
    await open(
      t,
      FakeAgentSession(
        pending: PowerPending(
          PowerAction.shutdown,
          DateTime.now().toUtc().add(const Duration(minutes: 5)),
        ),
      ),
    );
    expect(find.textContaining('saatinde kapanacak'), findsOneWidget);
  });

  testWidgets('cihaz silinince Cihazlar listesine dönülür', (t) async {
    final s = await open(t, FakeAgentSession());
    await ProviderScope.containerOf(t.element(find.byType(DevicePage)))
        .read(pairedAgentsProvider.notifier)
        .remove('pc-1');
    await settle(t);
    expect(find.text('Cihazlar listesi'), findsOneWidget);
    expect(s.closed, isTrue);
  });
}
