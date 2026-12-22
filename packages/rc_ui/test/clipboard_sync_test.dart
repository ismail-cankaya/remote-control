import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

/// Panonun kendiliğinden eşitlenmesi (ADR-0043).
void main() {
  late FakeAgentSession s;
  late FakeLocalClipboard local;
  late FakeAdmin admin;
  late FakeGateway gw;
  late FakeTray tray;

  setUp(() {
    s = FakeAgentSession(capabilities: withClipboard(caps()));
    local = FakeLocalClipboard();
    admin = FakeAdmin();
  });

  Future<ProviderContainer> open(
    WidgetTester t, {
    bool pc = false,
    AppPrefs prefs = const AppPrefs(),
    List<PairedAgent>? agents,
    FakeGateway? gateway,
  }) async {
    gw = gateway ?? FakeGateway(sessions: [s]);
    tray = FakeTray();
    if (pc) tall(t);
    await t.pumpWidget(
      app(
        pc
            ? const PcShell(thisDevice: SizedBox(), settings: SizedBox())
            : const PhoneShell(thisDevice: SizedBox(), settings: SizedBox()),
        store: FakeStore(agents ?? [agent('pc-1')]),
        gateway: gw,
        clipboard: local,
        admin: admin,
        tray: pc ? tray : null,
        prefs: prefs,
      ),
    );
    await settle(t);
    return ProviderScope.containerOf(
      t.element(find.byType(pc ? PcShell : PhoneShell)),
    );
  }

  ClipboardMark mark(String id, [Duration age = Duration.zero]) =>
      ClipboardMark(id, age);
  Future<void> remoteCopies(WidgetTester t, String id, String text) async {
    s.remoteClipboard = ClipboardContent(text: text);
    s.clipboardChanges_.add(id);
    await settle(t);
  }

  Future<void> phoneCopies(WidgetTester t, String id, String text) async {
    local
      ..content = ClipboardContent(text: text)
      ..marked = mark(id);
    local.changes_.add(null);
    await settle(t);
  }

  Future<void> pcCopies(WidgetTester t, String text) async {
    local.content = ClipboardContent(text: text);
    admin.events_.add(const RcEvent('admin.clipboard.changed', {}));
    await settle(t);
  }

  testWidgets('PC\'de kopyalanan cihaz sayfası açılmadan telefona gelir', (
    t,
  ) async {
    final c = await open(t);
    expect(gw.openCalls, 1);
    await remoteCopies(t, 'x1', 'merhaba');
    expect(local.writes, [('merhaba', false)]);
    expect(
      c.read(clipboardSyncStatusProvider)['pc-1']!.outcome,
      ClipboardOutcome.received,
    );
    // Aynı kopyalamanın ikinci haberi yeniden yazmaz.
    s.clipboardChanges_.add('x1');
    await settle(t);
    expect(local.writes, hasLength(1));
    // Alınan metin geri gönderilmez.
    local.marked = null;
    local.changes_.add(null);
    await settle(t);
    expect(s.sentClipboard, isEmpty);
    expect(local.reads, isEmpty);
  });

  testWidgets('görsel yalnız açıksa gelir; bilgisayardan telefona gider', (
    t,
  ) async {
    final png = Uint8List.fromList([1, 2, 3]);
    s = FakeAgentSession(capabilities: withClipboard(caps(), image: true))
      ..remoteImage = ClipboardImage(data: png);
    final c = await open(t);
    s.clipboardImageChanges_.add('g1');
    await settle(t);
    expect(local.images, isEmpty); // başta kapalı
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(clipboardImages: {'pc-1'}));
    s.clipboardImageChanges_.add('g2');
    await settle(t);
    expect(local.images, [png]);
    s.remoteImage = const ClipboardImage(sensitive: true);
    s.clipboardImageChanges_.add('g3');
    await settle(t);
    expect(local.images, hasLength(1));
    expect(
      c.read(clipboardSyncStatusProvider)['pc-1']!.outcome,
      ClipboardOutcome.sensitive,
    );
  });

  testWidgets('telefonda kopyalanan görsel bilgisayara gider', (t) async {
    final jpeg = Uint8List.fromList([7, 8]);
    s = FakeAgentSession(capabilities: withClipboard(caps(), image: true));
    final c = await open(t);
    Future<void> copy(String id) async {
      local
        ..image = ClipboardImage(data: jpeg)
        ..marked = ClipboardMark(id, Duration.zero, image: true);
      local.changes_.add(null);
      await settle(t);
    }

    await copy('1');
    expect(s.sentImages, isEmpty); // başta kapalı
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(clipboardImages: {'pc-1'}));
    await copy('2');
    expect(s.sentImages, [jpeg]);
    expect(local.reads, isEmpty); // metin okunmaz
    await phoneCopies(t, '3', 'metin');
    expect(s.sentClipboard, [('metin', false)]);
    expect(s.sentImages, hasLength(1));
  });

  testWidgets('bilgisayarda kopyalanan görsel telefona gönderilir', (t) async {
    final png = Uint8List.fromList([4, 5]);
    s = FakeAgentSession(
      info: androidInfo,
      capabilities: withClipboard(androidCaps(), image: true),
    );
    local.image = ClipboardImage(data: png);
    await open(
      t,
      pc: true,
      agents: [agent('tel').copyWith(platform: 'android')],
      prefs: const AppPrefs(clipboardImages: {'tel'}),
    );
    admin.events_.add(
      const RcEvent('admin.clipboard.changed', {'kind': 'image'}),
    );
    await settle(t);
    expect(s.sentImages, [png]);
    expect(s.sentClipboard, isEmpty);
    // Bilgisayar başka cihazdan görsel almaz.
    s.clipboardImageChanges_.add('g');
    await settle(t);
    expect(local.images, isEmpty);
  });

  testWidgets('telefonda kopyalanan bir kez gider', (t) async {
    await open(t);
    await phoneCopies(t, '1', 'a\r\nb');
    expect(s.sentClipboard, [('a\nb', false)]);
    // Uygulama yeniden öne geldi; yeni kopyalama yok: pano okunmaz.
    local.changes_.add(null);
    await settle(t);
    expect(local.reads, hasLength(1));
    // Arka planda pano görünmezken bakıldı, sonra öne gelindi: yine gönderilmez.
    local.marked = null;
    local.changes_.add(null);
    await settle(t);
    local.marked = mark('1');
    local.changes_.add(null);
    await settle(t);
    expect(s.sentClipboard, hasLength(1));
    await phoneCopies(t, '2', 'c');
    expect(s.sentClipboard.last, ('c', false));
  });

  testWidgets('PC\'de kopyalanan bütün eşleşmiş cihazlara gider', (t) async {
    final s2 = FakeAgentSession(
      info: androidInfo,
      capabilities: withClipboard(
        androidCaps(),
        read: CapabilityState.unsupported,
      ),
    );
    await open(
      t,
      pc: true,
      agents: [
        agent('pc-1'),
        agent('tel').copyWith(platform: 'android'),
      ],
      gateway: _ById({'pc-1': s, 'tel': s2}),
    );
    await pcCopies(t, 'selam');
    expect(s.sentClipboard, [('selam', false)]);
    expect(s2.sentClipboard, [('selam', false)]);
    // Pencere kapatılınca eşitleme sürsün diye saat yanında kalır.
    expect(tray.active, [true]);
  });

  testWidgets('gizli, boş ve çok uzun metin aktarılmaz', (t) async {
    final c = await open(t);
    ClipboardOutcome? last() =>
        c.read(clipboardSyncStatusProvider)['pc-1']?.outcome;
    local
      ..content = const ClipboardContent(text: 'parola1', sensitive: true)
      ..marked = mark('1');
    local.changes_.add(null);
    await settle(t);
    expect(local.reads, [false]);
    expect(last(), ClipboardOutcome.sensitive);
    await phoneCopies(t, '2', 'ş' * 70000);
    expect(last(), ClipboardOutcome.tooLarge);
    await phoneCopies(t, '3', '');
    expect(s.sentClipboard, isEmpty);

    s.remoteClipboard = const ClipboardContent(text: 'p', sensitive: true);
    s.clipboardChanges_.add('x');
    await settle(t);
    expect(last(), ClipboardOutcome.sensitive);
    expect(local.writes, isEmpty);
    expect(s.calls, isNot(contains('clipboard:true')));
  });

  testWidgets('kapalı cihazla bağlantı açılmaz; açılınca eşitlenir', (t) async {
    final c = await open(t, prefs: const AppPrefs(clipboardOff: {'pc-1'}));
    expect(gw.openCalls, 0);
    await phoneCopies(t, '1', 'a');
    expect(local.reads, isEmpty);
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(clipboardOff: {}));
    await settle(t);
    expect(s.sentClipboard, [('a', false)]);
    await c
        .read(appPrefsProvider.notifier)
        .change((p) => p.copyWith(clipboardOff: {'pc-1'}));
    await settle(t);
    await remoteCopies(t, 'x', 'b');
    expect(local.writes, isEmpty);
    expect(s.closed, isTrue);
  });

  group('bağlanınca en son kopyalanan kazanır', () {
    const min = Duration(minutes: 1);
    for (final (name, mine, theirs, sent, received) in [
      ('telefon yeni', min, min * 2, true, false),
      ('PC yeni', min * 2, min, false, true),
      ('ikisi de eski', min * 6, min * 7, false, false),
      ('yalnız PC', null, min, false, true),
      ('yalnız telefon', min, null, true, false),
    ]) {
      testWidgets(name, (t) async {
        local.content = const ClipboardContent(text: 'telefon');
        if (mine != null) local.marked = mark('1', mine);
        s.remoteClipboard = const ClipboardContent(text: 'pc');
        if (theirs != null) s.remoteMark = mark('x', theirs);
        await open(t);
        expect(s.sentClipboard, [if (sent) ('telefon', false)]);
        expect(local.writes, [if (received) ('pc', false)]);
      });
    }
  });

  testWidgets('eski ajan izlemeyi bilmiyor: yalnız gönderilir', (t) async {
    s.watchError = const RcRemoteException('unknown_method', 'yok');
    await open(t);
    await phoneCopies(t, '1', 'a');
    expect(s.sentClipboard, [('a', false)]);
    expect(local.writes, isEmpty);
  });

  testWidgets('pano meşgulse yeniden denenir', (t) async {
    await open(t);
    local.error = const LocalClipboardException('busy');
    s.remoteClipboard = const ClipboardContent(text: 'a');
    s.clipboardChanges_.add('x');
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    local.error = null;
    await t.pump(kClipboardRetry);
    await settle(t);
    expect(local.writes, [('a', false)]);
  });

  testWidgets('ilk açılış başarısızsa denenir; eşitlenmemiş metin gider', (
    t,
  ) async {
    final g = FakeGateway(
      sessions: [s],
      openError: const RcUnreachableException('h', 1),
    );
    await open(t, gateway: g);
    await phoneCopies(t, '1', 'a');
    expect(s.sentClipboard, isEmpty);
    g.openError = null;
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(s.sentClipboard, [('a', false)]);
  });

  testWidgets('telefon arka plandayken denenmez, öne gelince denenir', (
    t,
  ) async {
    void life(AppLifecycleState v) =>
        t.binding.handleAppLifecycleStateChanged(v);
    addTearDown(() => life(AppLifecycleState.resumed));
    final g = FakeGateway(
      sessions: [s],
      openError: const RcUnreachableException('h', 1),
    );
    await open(t, gateway: g);
    life(AppLifecycleState.inactive);
    life(AppLifecycleState.hidden);
    life(AppLifecycleState.paused);
    // Kurulmuş bir deneme kalabilir; sonrası durur.
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    final calls = g.openCalls;
    await t.pump(const Duration(minutes: 5));
    expect(g.openCalls, calls);
    g.openError = null;
    life(AppLifecycleState.hidden);
    life(AppLifecycleState.inactive);
    life(AppLifecycleState.resumed);
    await settle(t);
    expect(g.openCalls, calls + 1);
    await remoteCopies(t, 'x', 'a');
    expect(local.writes, hasLength(1));
  });

  testWidgets('arka planda kopan bağlantı öne gelene kadar denenmez', (
    t,
  ) async {
    void life(AppLifecycleState v) =>
        t.binding.handleAppLifecycleStateChanged(v);
    addTearDown(() => life(AppLifecycleState.resumed));
    // `drop` sahte zamanda işlesin diye oturum burada kurulur.
    s = FakeAgentSession(capabilities: withClipboard(caps()));
    final s2 = FakeAgentSession(capabilities: withClipboard(caps()));
    await open(t, gateway: FakeGateway(sessions: [s, s2]));
    await phoneCopies(t, '1', 'a');
    life(AppLifecycleState.inactive);
    life(AppLifecycleState.hidden);
    life(AppLifecycleState.paused);
    // Bağlantı sürerken arka planda da gelir.
    await remoteCopies(t, 'x', 'b');
    expect(local.writes, [('b', false)]);
    s.drop();
    await settle(t);
    await t.pump(const Duration(minutes: 5));
    expect(gw.openCalls, 1);
    life(AppLifecycleState.hidden);
    life(AppLifecycleState.inactive);
    life(AppLifecycleState.resumed);
    await settle(t);
    expect(gw.openCalls, 2);
    // Daha önce giden metin yeni bağlantıda yeniden gitmez.
    expect(s2.sentClipboard, isEmpty);
  });
}

class _ById extends FakeGateway {
  _ById(this.byId);
  final Map<String, FakeAgentSession> byId;
  @override
  Future<AgentSession> open(PairedAgent a) async => byId[a.deviceId]!;
}
