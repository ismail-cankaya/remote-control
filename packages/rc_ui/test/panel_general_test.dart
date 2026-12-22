import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  final a = agent('pc-1');

  Future<FakeGateway> open(
    WidgetTester t, {
    FakeAgentSession? session,
    FakeGateway? gateway,
    FakeStore? store,
    DeviceSection section = DeviceSection.overview,
  }) async {
    tall(t);
    final gw =
        gateway ?? FakeGateway(sessions: [session ?? FakeAgentSession()]);
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: section),
        store: store ?? FakeStore([a]),
        gateway: gw,
      ),
    );
    await settle(t);
    return gw;
  }

  ListTile tile(WidgetTester t, String title) => t.widget<ListTile>(
    find.ancestor(of: find.text(title), matching: find.byType(ListTile)).first,
  );

  testWidgets('shows device info and address', (t) async {
    await open(t);
    expect(find.text('Çalışma Masası PC'), findsWidgets);
    expect(find.text('Windows 11 Pro (26200)'), findsWidgets);
    expect(find.text('0.1.0'), findsOneWidget);
    expect(find.text('192.168.1.20:47800'), findsOneWidget);
  });

  testWidgets('capabilities disable lock and audio when no session', (t) async {
    await open(
      t,
      section: DeviceSection.power,
      session: FakeAgentSession(capabilities: caps(session: false)),
    );
    expect(tile(t, 'Kilitle').enabled, isFalse);
    expect(tile(t, 'Oturumu kapat').enabled, isFalse);
    expect(tile(t, 'Kapat').enabled, isTrue);
    expect(find.text('Oturum açık değil'), findsWidgets);
    await openSection(t, DeviceSection.audio);
    expect(find.text('Oturum açık değil'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    expect(find.byTooltip('Oynat/Duraklat'), findsNothing);
  });

  testWidgets('unsupported hibernate is disabled with reason', (t) async {
    await open(
      t,
      section: DeviceSection.power,
      session: FakeAgentSession(
        capabilities: caps(except: {Cap.powerHibernate}),
      ),
    );
    expect(tile(t, 'Hazırda beklet').enabled, isFalse);
    expect(find.text('Bu bilgisayarda kullanılamıyor'), findsOneWidget);
  });

  testWidgets('capability change event enables lock live', (t) async {
    final s = FakeAgentSession(capabilities: caps(session: false));
    await open(t, section: DeviceSection.power, session: s);
    expect(tile(t, 'Kilitle').enabled, isFalse);
    s.changes.add(caps());
    await settle(t);
    expect(tile(t, 'Kilitle').enabled, isTrue);
    await openSection(t, DeviceSection.audio);
    expect(find.byType(Slider), findsOneWidget);
  });

  testWidgets('shutdown asks confirmation with delay and force options', (
    t,
  ) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('Kapat'));
    await settle(t);
    expect(find.text('Bilgisayar kapatılsın mı?'), findsOneWidget);
    expect(find.text('Açık uygulamaları zorla kapat'), findsOneWidget);
    // Vazgeç: hiçbir şey gönderilmez.
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(s.calls, isEmpty);

    await t.tap(find.text('Kapat'));
    await settle(t);
    await t.tap(find.text('30 sn sonra'));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Kapat'));
    await settle(t);
    expect(s.calls, ['shutdown:30:false']);
    expect(find.text('Kapatma zamanlandı'), findsOneWidget);
  });

  testWidgets('restart with force sends force true', (t) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('Yeniden başlat'));
    await settle(t);
    await t.tap(find.text('Açık uygulamaları zorla kapat'));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Yeniden başlat'));
    await settle(t);
    expect(s.calls, ['restart:0:true']);
  });

  testWidgets('pending shutdown shows banner and cancel calls cancelPower', (
    t,
  ) async {
    final at = DateTime.now().toUtc().add(const Duration(minutes: 5));
    final s = FakeAgentSession(pending: PowerPending(PowerAction.shutdown, at));
    await open(t, section: DeviceSection.power, session: s);
    final time = DateFormat('HH:mm:ss').format(at.toLocal());
    expect(find.text('Bilgisayar $time saatinde kapanacak'), findsOneWidget);
    await t.tap(find.text('İptal et'));
    await settle(t);
    expect(s.calls, ['cancelPower']);
    expect(find.text('Bilgisayar $time saatinde kapanacak'), findsNothing);
    expect(find.text('Kapatma iptal edildi'), findsOneWidget);
  });

  testWidgets('failed cancel does not claim nothing to cancel', (t) async {
    final at = DateTime.now().toUtc().add(const Duration(minutes: 5));
    final s = FakeAgentSession(pending: PowerPending(PowerAction.shutdown, at))
      ..cancelError = const RcTimeoutException('power.cancel');
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('İptal et'));
    await t.pump();
    await t.pump();
    expect(
      find.textContaining('Cihaz zamanında yanıt vermedi'),
      findsOneWidget,
    );
    // Snackbar kuyruğundaki sonraki mesajlar da yanıltıcı olmamalı.
    final seen = <String>{};
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(seconds: 1));
      for (final e in find.byType(SnackBar).evaluate()) {
        seen.add(((e.widget as SnackBar).content as Text).data!);
      }
    }
    expect(seen, isNot(contains('İptal edilecek kapatma yok')));
    expect(seen, isNot(contains('Kapatma iptal edildi')));
  });

  testWidgets('scheduling with delay shows pending banner', (t) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('Yeniden başlat'));
    await settle(t);
    await t.tap(find.text('5 dk sonra'));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Yeniden başlat'));
    await settle(t);
    expect(find.textContaining('saatinde yeniden başlayacak'), findsOneWidget);
  });

  testWidgets('sleep warns cannot wake remotely', (t) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('Uyku'));
    await settle(t);
    expect(find.textContaining('telefondan uyandıramazsınız'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Uyku'));
    await settle(t);
    expect(s.calls, ['sleep']);
  });

  testWidgets('logoff asks confirmation and lock does not', (t) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('Kilitle'));
    await settle(t);
    expect(s.calls, ['lock']);
    expect(find.text('Bilgisayar kilitlendi'), findsOneWidget);
    await t.tap(find.text('Oturumu kapat'));
    await settle(t);
    expect(find.text('Oturum kapatılsın mı?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Oturumu kapat'));
    await settle(t);
    expect(s.calls, ['lock', 'logoff:false']);
  });

  testWidgets('volume slider sends setVolume on release', (t) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.audio, session: s);
    expect(t.widget<Slider>(find.byType(Slider)).value, 35);
    await t.drag(find.byType(Slider), const Offset(150, 0));
    await settle(t);
    final sets = s.calls.where((c) => c.startsWith('setVolume:')).toList();
    expect(sets, hasLength(1));
    expect(int.parse(sets.single.split(':')[1]), greaterThan(35));
    await t.tap(find.byTooltip('Sesi kapat'));
    await settle(t);
    expect(s.calls.last, 'setMuted:true');
    expect(find.byTooltip('Sesi aç'), findsOneWidget);
  });

  testWidgets('media keys call mediaKey', (t) async {
    final s = FakeAgentSession();
    await open(t, section: DeviceSection.audio, session: s);
    for (final tip in ['Önceki', 'Oynat/Duraklat', 'Sonraki', 'Durdur']) {
      await t.tap(find.byTooltip(tip));
      await t.pump();
    }
    await settle(t);
    expect(s.calls, [
      'media:previous',
      'media:playPause',
      'media:next',
      'media:stop',
    ]);
  });

  testWidgets('system cards show cpu, memory, disks, uptime, battery', (
    t,
  ) async {
    await open(
      t,
      session: FakeAgentSession(
        sys: sampleSys(
          battery: const BatteryInfo(80, true),
          window: 'Belge1 - Word',
        ),
      ),
    );
    expect(find.text('%12 · AMD Ryzen 7 · 16 çekirdek'), findsOneWidget);
    expect(find.text('12,0 GB / 32,0 GB'), findsOneWidget);
    expect(find.text('C: Sistem'), findsOneWidget);
    expect(find.text('375,0 GB boş / 931,5 GB'), findsOneWidget);
    expect(find.text('1 sa 30 dk'), findsOneWidget);
    expect(find.text('%80 · şarj oluyor'), findsOneWidget);
    expect(find.text('Belge1 - Word'), findsOneWidget);
    expect(find.text('↓ 1,2 KB/sn · ↑ 800 B/sn'), findsOneWidget);
  });

  testWidgets('android: unknown cpu usage shows dash, no bar', (t) async {
    await open(
      t,
      session: FakeAgentSession(
        sys: sampleSys(cpu: const CpuInfo('', 9, null)),
      ),
    );
    expect(find.text('— · 9 çekirdek'), findsOneWidget);
    // Yalnız bellek ölçeri çizilir.
    expect(
      [for (final m in t.widgetList<MeterBar>(find.byType(MeterBar))) m.label],
      ['Bellek'],
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is LinearProgressIndicator && w.value != null,
      ),
      findsOneWidget,
    );
  });

  testWidgets('polling every 3 s stops when panel closed', (t) async {
    tall(t);
    final s = FakeAgentSession();
    final gw = FakeGateway(sessions: [s]);
    await t.pumpWidget(
      app(DeviceHarness(a), store: FakeStore([a]), gateway: gw),
    );
    await settle(t);
    expect(find.byType(DevicePage), findsOneWidget);
    final first = s.sysCalls;
    expect(first, 1);
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(s.sysCalls, 2);
    ProviderScope.containerOf(t.element(find.byType(DevicePage)))
        .read(navProvider.notifier)
        .closeDevice();
    await settle(t);
    expect(s.closed, isTrue);
    final after = s.sysCalls;
    await t.pump(const Duration(seconds: 10));
    expect(s.sysCalls, after);
  });

  testWidgets('failed first connect reconnects on button', (t) async {
    final gw = await open(
      t,
      section: DeviceSection.power,
      gateway: FakeGateway(
        openError: const RcUnreachableException('192.168.1.20', 47800),
      ),
    );
    expect(find.textContaining('Cihaza ulaşılamadı'), findsOneWidget);
    gw.openError = null;
    await t.tap(find.text('Yeniden bağlan'));
    await settle(t);
    expect(gw.openCalls, 2);
    expect(find.text('Kilitle'), findsOneWidget);
  });

  testWidgets('unavailable during action shows Turkish message', (t) async {
    final s = FakeAgentSession()
      ..actionError = const RcRemoteException(
        'unavailable',
        'Kullanıcı oturumu açık değil',
      );
    await open(t, section: DeviceSection.power, session: s);
    await t.tap(find.text('Kilitle'));
    await settle(t);
    expect(find.text('Kullanıcı oturumu açık değil'), findsOneWidget);
  });

  testWidgets('remove device asks confirmation', (t) async {
    final store = FakeStore([a]);
    await open(t, store: store);
    await t.tap(find.byTooltip('Cihazı kaldır'));
    await settle(t);
    expect(find.textContaining('kaldırılsın mı?'), findsOneWidget);
    await t.tap(find.text('İptal'));
    await settle(t);
    expect(store.agents, hasLength(1));
    await t.tap(find.byTooltip('Cihazı kaldır'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Kaldır'));
    await settle(t);
    expect(store.agents, isEmpty);
  });

  testWidgets('pin mismatch shows identity warning and does not retry', (
    t,
  ) async {
    final gw = await open(
      t,
      gateway: FakeGateway(openError: const RcPinMismatchException('aa', 'bb')),
    );
    await t.pump(const Duration(seconds: 30));
    await settle(t);
    expect(
      find.text(
        'Cihazın kimliği değişti — güvenlik için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Yeniden bağlan'), findsNothing);
    expect(gw.openCalls, 1);
  });

  testWidgets('unreachable shows error and reconnect, no endless spinner', (
    t,
  ) async {
    tall(t);
    final gw = FakeGateway(
      openError: const RcUnreachableException('192.168.1.20', 47800),
      openDelay: const Duration(seconds: 2),
    );
    await t.pumpWidget(
      app(DeviceHarness(a), store: FakeStore([a]), gateway: gw),
    );
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await settle(t);
    expect(find.textContaining('Cihaza ulaşılamadı'), findsOneWidget);
    expect(find.text('Yeniden bağlan'), findsOneWidget);
  });

  testWidgets('revoked shows message and remove', (t) async {
    final store = FakeStore([a]);
    await open(
      t,
      store: store,
      gateway: FakeGateway(openError: const RcPairingException('revoked')),
    );
    expect(
      find.textContaining('Bu cihazla eşleşme iptal edilmiş'),
      findsOneWidget,
    );
    await t.tap(find.widgetWithText(OutlinedButton, 'Cihazı kaldır'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Kaldır'));
    await settle(t);
    expect(store.agents, isEmpty);
  });
}
