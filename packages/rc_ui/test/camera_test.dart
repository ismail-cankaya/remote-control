import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

Capabilities withCamera(CapabilityState s) {
  final c = androidCaps();
  return Capabilities(
    states: {...c.states, Cap.cameraStream: s},
    sessionActive: c.sessionActive,
    permissions: c.permissions,
  );
}

void main() {
  final phone = agent('tel', name: 'Galaxy').copyWith(platform: 'android');
  late FakeCameraPeer peer;
  var peers = 0;

  FakeAgentSession session(CapabilityState s) =>
      FakeAgentSession(info: androidInfo, capabilities: withCamera(s));

  Future<ProviderContainer> open(
    WidgetTester t,
    FakeGateway gw, {
    DeviceSection section = DeviceSection.camera,
    VirtualCamera? virtual,
    List<PairedAgent> others = const [],
    AppPrefs prefs = const AppPrefs(clipboardOff: {'tel'}),
  }) async {
    t.view.physicalSize = const Size(1300, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    peers = 0;
    await t.pumpWidget(
      app(
        const PcShell(
          thisDevice: SizedBox(),
          settings: SettingsPage(wide: true),
        ),
        store: FakeStore([phone, ...others]),
        gateway: gw,
        prefs: prefs,
        virtualCamera: virtual,
        cameraPeer: () {
          peers++;
          return peer = FakeCameraPeer();
        },
      ),
    );
    await settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(PcShell)));
    c.read(navProvider.notifier).openDevice('tel', section: section);
    await settle(t);
    return c;
  }

  testWidgets('telefonda başlatılmadıysa istek gitmez, nasıl açılacağı yazar', (
    t,
  ) async {
    final s = session(CapabilityState.noPermission);
    await open(t, FakeGateway(sessions: [s]));
    expect(find.text('Kamerayı telefonda başlatın'), findsOneWidget);
    expect(find.text('Görüntüyü aç'), findsNothing);
    expect(s.cameraCalls, isEmpty);
  });

  testWidgets('telefonda başlatılınca görüntü kendiliğinden gelir', (t) async {
    final s = session(CapabilityState.noPermission);
    await open(t, FakeGateway(sessions: [s]));
    s.changes.add(withCamera(CapabilityState.available));
    await settle(t);
    expect(s.cameraCalls, ['start', 'answer']);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    peer.statsCtl.add(const ScreenStats(fps: 30, latencyMs: 42));
    await settle(t);
    expect(find.text('Kamera açık · 30 kare/sn · 42 ms'), findsOneWidget);
  });

  testWidgets('ayarlar değişir; hata yayını bitirmez', (t) async {
    final s = session(CapabilityState.available);
    await open(t, FakeGateway(sessions: [s]));
    await t.tap(find.text('Arka'));
    await settle(t);
    await t.tap(find.text('1080p'));
    await settle(t);
    await t.tap(find.text('Döndür'));
    await settle(t);
    expect(s.cameraCalls.sublist(2), [
      'configure:back:null:null',
      'configure:null:1080p:null',
      'configure:null:null:90',
    ]);
    s.cameraConfigureError = const RcRemoteException(
      'unavailable',
      'Telefon öteki kameraya geçemedi',
    );
    await t.tap(find.text('Ön'));
    await settle(t);
    expect(find.text('Telefon öteki kameraya geçemedi'), findsOneWidget);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
  });

  testWidgets('başka sayfada sürer; kapatınca telefonda da kapanır', (t) async {
    final s = session(CapabilityState.available);
    final c = await open(t, FakeGateway(sessions: [s]));
    c.read(navProvider.notifier).openSection(DeviceSection.overview);
    await settle(t);
    expect(peer.closed, isFalse);
    c.read(navProvider.notifier).closeDevice();
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    expect(peer.closed, isFalse);
    expect(s.closed, isFalse, reason: 'cihaz bağlantısı kamera için açık');
    c
        .read(navProvider.notifier)
        .openDevice('tel', section: DeviceSection.camera);
    await settle(t);
    expect(peers, 1, reason: 'süren görüntü yeniden başlatılmaz');
    await t.ensureVisible(find.text('Kamerayı kapat'));
    await t.tap(find.text('Kamerayı kapat'));
    await settle(t);
    expect(s.cameraCalls.last, 'stop');
    expect(peer.closed, isTrue);
    c.read(navProvider.notifier).closeDevice();
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    expect(s.closed, isTrue, reason: 'kamera kapanınca bağlantı bırakılır');
  });

  testWidgets('telefondan durdurulunca biter ve yeniden istenmez', (t) async {
    final s = session(CapabilityState.available);
    await open(t, FakeGateway(sessions: [s]));
    s.changes.add(withCamera(CapabilityState.noPermission));
    s.cameraEventsCtl.add(const CameraStopped('camera_lost'));
    await settle(t);
    expect(peer.closed, isTrue);
    expect(s.cameraCalls, ['start', 'answer']);
    expect(find.textContaining('başka bir uygulamada'), findsOneWidget);
    expect(find.text('Kamerayı telefonda başlatın'), findsOneWidget);
  });

  testWidgets('bağlantı kopunca biter, bağlanınca kendiliğinden açılmaz', (
    t,
  ) async {
    final s = session(CapabilityState.available);
    final s2 = session(CapabilityState.noPermission);
    await open(t, FakeGateway(sessions: [s, s2]));
    s.drop();
    await settle(t);
    expect(peer.closed, isTrue);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(s2.cameraCalls, isEmpty);
    expect(find.text('Bağlantı koptuğu için kamera kapandı.'), findsOneWidget);
  });

  testWidgets('açılamazsa ajanın nedeni yazar', (t) async {
    final s = session(CapabilityState.available)
      ..cameraStartError = const RcRemoteException(
        'unavailable',
        'Kamera başka bir uygulamada kullanılıyor',
        {'reason': 'camera_in_use'},
      );
    await open(t, FakeGateway(sessions: [s]));
    expect(
      find.text('Kamera başka bir uygulamada kullanılıyor'),
      findsOneWidget,
    );
    expect(peers, 0);
  });

  testWidgets('beklerken kapatılırsa telefondaki kamera açık kalmaz', (
    t,
  ) async {
    final gate = Completer<void>();
    final s = session(CapabilityState.noPermission)..cameraGate = gate;
    final c = await open(t, FakeGateway(sessions: [s]));
    s.changes.add(withCamera(CapabilityState.available));
    // Bekleme göstergesi hiç durmaz: settle kullanılmaz.
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(s.cameraCalls, ['start']);
    await c.read(cameraSessionProvider('tel').notifier).stop();
    gate.complete();
    await settle(t);
    expect(peers, 0);
    expect(s.cameraCalls.last, 'stop');
  });

  SwitchRow everywhere(WidgetTester t) => t.widget(
    find.ancestor(
      of: find.text('Bütün uygulamalarda kullan'),
      matching: find.byType(SwitchRow),
    ),
  );

  testWidgets('bütün uygulamalarda: kapalı gelir, açılınca ize bağlanır', (
    t,
  ) async {
    final cam = FakeVirtualCamera();
    final s = session(CapabilityState.available);
    final c = await open(t, FakeGateway(sessions: [s]), virtual: cam);
    expect(everywhere(t).value, isFalse);
    expect(cam.calls, isEmpty);
    everywhere(t).onChanged!(true);
    await settle(t);
    expect(cam.calls, ['start:camera-iz']);
    expect(find.textContaining("Kamera'yı seçin"), findsOneWidget);
    everywhere(t).onChanged!(false);
    await settle(t);
    expect(cam.calls, ['start:camera-iz', 'stop:camera-iz']);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
    everywhere(t).onChanged!(true);
    await settle(t);
    await c.read(cameraSessionProvider('tel').notifier).stop();
    await settle(t);
    expect(cam.calls.last, 'stop:camera-iz');
  });

  testWidgets('açık bırakıldıysa kamerayla başlar; engel açıklanır', (t) async {
    final cam = FakeVirtualCamera()
      ..startError = const VirtualCameraException('x', denied: true);
    final s = session(CapabilityState.available);
    await open(
      t,
      FakeGateway(sessions: [s]),
      virtual: cam,
      prefs: const AppPrefs(clipboardOff: {'tel'}, cameraEverywhere: true),
    );
    expect(cam.calls, ['start:camera-iz']);
    expect(find.textContaining('Gizlilik ve güvenlik'), findsOneWidget);
    expect(find.byKey(const Key('fakeVideo')), findsOneWidget);
  });

  testWidgets('kapanış sürerken yeniden başlatma bağlantıyı açık bırakmaz', (
    t,
  ) async {
    final cam = FakeVirtualCamera()..stopGate = Completer();
    final s = session(CapabilityState.available);
    final c = await open(
      t,
      FakeGateway(sessions: [s]),
      virtual: cam,
      prefs: const AppPrefs(clipboardOff: {'tel'}, cameraEverywhere: true),
    );
    final n = c.read(cameraSessionProvider('tel').notifier);
    unawaited(n.stop());
    unawaited(n.start());
    await settle(t);
    cam.stopGate!.complete();
    cam.stopGate = null;
    await settle(t);
    c.read(navProvider.notifier).closeDevice();
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    expect(s.closed, isFalse, reason: 'yeni görüntü bağlantıyı tutar');
    unawaited(n.stop());
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    expect(s.closed, isTrue);
  });

  testWidgets('ikinci telefon sanal kamerayı alır; kapanınca geri verir', (
    t,
  ) async {
    final cam = FakeVirtualCamera();
    final c = await open(
      t,
      FakeGateway(
        sessions: [
          session(CapabilityState.available),
          session(CapabilityState.available),
        ],
      ),
      virtual: cam,
      others: [agent('tel2', name: 'Pixel').copyWith(platform: 'android')],
      prefs: const AppPrefs(
        clipboardOff: {'tel', 'tel2'},
        cameraEverywhere: true,
      ),
    );
    peer.videoTrackId = 'iz-1';
    SharedCamera shared(String id) => c.read(cameraSessionProvider(id)).shared;
    expect(shared('tel'), SharedCamera.on);
    final second = c.read(cameraSessionProvider('tel2').notifier);
    unawaited(second.start());
    await settle(t);
    expect(shared('tel2'), SharedCamera.on);
    expect(shared('tel'), SharedCamera.off);
    unawaited(second.stop());
    await settle(t);
    expect(shared('tel'), SharedCamera.on);
    expect(cam.calls.last, 'start:iz-1');
  });

  testWidgets('Windows 10 ve eksik kurulumda anahtar pasif', (t) async {
    for (final (cam, text) in [
      (FakeVirtualCamera(supported: false), 'Windows 11 gerekir'),
      (FakeVirtualCamera(installed: false), 'kurulum paketinden'),
    ]) {
      await open(
        t,
        FakeGateway(sessions: [session(CapabilityState.available)]),
        virtual: cam,
        prefs: const AppPrefs(clipboardOff: {'tel'}, cameraEverywhere: true),
      );
      expect(find.textContaining(text), findsOneWidget);
      expect(everywhere(t).onChanged, isNull);
      expect(cam.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('kare gelmezse söylenir', (t) async {
    final s = session(CapabilityState.available);
    await open(t, FakeGateway(sessions: [s]));
    await t.pump(kCameraNoVideoAfter + const Duration(seconds: 1));
    expect(find.textContaining('görüntü gelmiyor'), findsOneWidget);
  });

  testWidgets('Genel bakış kutusu kamera sayfasını açar; eski telefonda yok', (
    t,
  ) async {
    final s = session(CapabilityState.noPermission);
    final c = await open(
      t,
      FakeGateway(sessions: [s]),
      section: DeviceSection.overview,
    );
    await t.tap(find.text('Telefonu bilgisayarın kamerası olarak kullanın'));
    await settle(t);
    expect(c.read(navProvider).section, DeviceSection.camera);
    expect(
      visibleSections(androidCaps(), 'android').map((x) => x.def.id),
      isNot(contains(DeviceSection.camera)),
    );
    // Telefondaki kumandada görünmez.
    expect(
      visibleSections(
        withCamera(CapabilityState.available),
        'android',
        pc: false,
      ).map((x) => x.def.id),
      isNot(contains(DeviceSection.camera)),
    );
  });
}
