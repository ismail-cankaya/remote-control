import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/support/call_box.dart';
import 'package:rc_ui/src/support/support_peer.dart' show pickCamera;

import 'fake_admin.dart';
import 'fakes.dart';

void main() {
  final a = agent('pc-1');
  const both = {SupportMedium.pcMic, SupportMedium.adminMic};
  const all = {...SupportMedium.values};

  group('kumanda', () {
    late FakeAgentSession session;
    late FakeSupportPeer peer;
    late FakeSupportHost host;
    late int peers;

    Future<ProviderContainer> open(WidgetTester t) async {
      tall(t);
      session = FakeAgentSession(
        capabilities: caps(
          extra: {
            Cap.supportCall,
            Cap.supportVideo,
            Cap.supportAdd,
            Cap.adminElevation,
            Cap.adminRemote,
            Cap.screenView,
            Cap.screenControl,
          },
        ),
      );
      session.elevation.active = true;
      peer = FakeSupportPeer();
      host = FakeSupportHost();
      peers = 0;
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.call),
          store: FakeStore([a]),
          gateway: FakeGateway(sessions: [session]),
          supportPeer: () {
            peers++;
            return peer;
          },
          supportHost: host,
          screenPeer: FakeScreenPeer.new,
        ),
      );
      await settle(t);
      return ProviderScope.containerOf(t.element(find.byType(DevicePage)));
    }

    Future<void> event(WidgetTester t, SupportEvent e) async {
      session.support.events_.add(e);
      await settle(t);
    }

    Future<void> request(WidgetTester t) async {
      await t.tap(find.text('Görüşme iste'));
      await settle(t);
    }

    testWidgets('istek, kabul, bağlanma ve bitirme', (t) async {
      final c = await open(t);
      await request(t);
      expect(session.support.calls, ['request pcMic,adminMic']);
      expect(host.calls, ['start Çalışma Masası PC mic']);
      expect(find.text('Bilgisayarda kabul bekleniyor'), findsOneWidget);
      expect(find.text('Vazgeç'), findsOneWidget);
      expect(peers, 0, reason: 'kabulden önce mikrofon açılmaz');

      await event(
        t,
        const SupportStateChanged('g1', SupportState.connecting, both),
      );
      await event(t, const SupportSdp('başka', 'x'));
      expect(peers, 0);
      await event(t, const SupportSdp('g1', 'teklif'));
      expect(peer.open, isNotEmpty);
      expect(session.support.calls.last, 'answer cevap');
      await event(
        t,
        const SupportStateChanged('g1', SupportState.active, both),
      );
      expect(find.text('Görüşme sürüyor'), findsOneWidget);

      // Başka bölümde görüşme satırı durur, dokununca geri gelir.
      await openSection(t, DeviceSection.overview);
      expect(peer.closed, isFalse);
      await t.tap(find.text('Görüşme sürüyor'));
      await settle(t);
      await t.tap(find.text('Mikrofonumu kapat'));
      await settle(t);
      expect(peer.open, isEmpty);
      expect(session.support.calls.last, 'close adminMic');
      await event(t, const SupportMediaChanged('g1', {SupportMedium.pcMic}));
      expect(find.text('Mikrofonumu kapat'), findsNothing);

      host.onStop = () => expect(peer.closed, isTrue);
      await t.tap(find.text('Görüşmeyi bitir'));
      await settle(t);
      expect(session.support.calls.last, 'end');
      expect(peer.closed, isTrue);
      expect(host.calls.last, 'stop');
      expect(find.text('Görüşme bitti'), findsOneWidget);
      expect(c.read(supportCallProvider)!.live, isFalse);
    });

    testWidgets(
      'sormadan başlayan görüşme: düğme, geri sayım, mikrofon sonra',
      (t) async {
        final c = await open(t);
        session.admin.events_.add(
          const RcEvent('admin.settings.changed', {
            'elevationMethod': 'password',
            'allowDirectCall': true,
          }),
        );
        await settle(t);
        expect(find.text('Görüşme iste'), findsNothing);
        expect(
          find.text('Sorulmadan başlar. Bilgisayarda görüşme uyarısı görünür.'),
          findsOneWidget,
        );
        await t.tap(find.text('Görüşmeyi başlat'));
        await settle(t);
        await event(
          t,
          const SupportStateChanged(
            'g1',
            SupportState.opening,
            both,
            startsIn: 5,
          ),
        );
        expect(find.text('5 saniye sonra başlıyor'), findsOneWidget);
        expect(peers, 0);
        await event(
          t,
          const SupportStateChanged('g1', SupportState.connecting, both),
        );
        expect(find.text('Bağlanıyor'), findsOneWidget);
        await t.tap(find.text('Görüşmeyi bitir'));
        await settle(t);

        // Yönetici Modu kapanınca yeniden sorulur.
        session.elevation.active = false;
        c.invalidate(elevationProvider('pc-1'));
        await settle(t);
        expect(find.text('Görüşme iste'), findsOneWidget);
      },
    );

    testWidgets('dört ortam: görüntüler, kapatma ve kamera çevirme', (t) async {
      await open(t);
      await t.tap(find.text('Görüntü al'));
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      await request(t);
      expect(session.support.calls, ['request pcMic,adminMic,pcCam,adminCam']);
      expect(host.calls, ['start Çalışma Masası PC mic cam video']);
      await event(
        t,
        const SupportStateChanged('g1', SupportState.connecting, all),
      );
      await event(t, const SupportSdp('g1', 'teklif'));
      expect(peer.open, {SupportMedium.adminMic, SupportMedium.adminCam});
      expect(find.bySemanticsLabel('Kendi kameranız'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Çalışma Masası PC kamerası'),
        findsOneWidget,
      );
      await t.tap(find.text('Ön / arka kamera'));
      await settle(t);
      expect(peer.flips, 1);
      await t.tap(find.text('Kameramı kapat'));
      await settle(t);
      expect(peer.open, {SupportMedium.adminMic});
      await event(
        t,
        const SupportMediaChanged('g1', {
          SupportMedium.pcMic,
          SupportMedium.adminMic,
          SupportMedium.pcCam,
        }),
      );
      expect(host.calls.last, 'start Çalışma Masası PC mic video');
      expect(find.bySemanticsLabel('Kendi kameranız'), findsNothing);
      expect(find.text('Ön / arka kamera'), findsNothing);
    });

    testWidgets('ses kabul, görüntü ret: kamera açılmaz ve yazılır', (t) async {
      await open(t);
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      await request(t);
      await event(
        t,
        const SupportStateChanged('g1', SupportState.opening, both),
      );
      expect(host.calls.last, 'start Çalışma Masası PC mic');
      expect(
        find.text('Bilgisayarda kabul edilmedi: Görüntü gönder'),
        findsOneWidget,
      );
      await event(t, const SupportSdp('g1', 'teklif'));
      expect(peer.opened, {SupportMedium.adminMic});
    });

    testWidgets('kamera açılamazsa ses sürer', (t) async {
      await open(t);
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      await request(t);
      peer.broken.add(SupportMedium.adminCam);
      await event(
        t,
        const SupportStateChanged('g1', SupportState.connecting, {
          ...both,
          SupportMedium.adminCam,
        }),
      );
      await event(t, const SupportSdp('g1', 'teklif'));
      expect(session.support.calls, contains('close adminCam failed'));
      await event(
        t,
        const SupportMediaChanged('g1', both, failed: SupportMedium.adminCam),
      );
      expect(peer.open, {SupportMedium.adminMic});
      expect(find.textContaining('Görüntü gönder açılamadı'), findsOneWidget);
      expect(find.text('Görüşmeyi bitir'), findsOneWidget);
    });

    Future<void> active(WidgetTester t) async {
      await request(t);
      await event(
        t,
        const SupportStateChanged('g1', SupportState.connecting, both),
      );
      await event(t, const SupportSdp('g1', 'teklif'));
      await event(
        t,
        const SupportStateChanged('g1', SupportState.active, both),
      );
    }

    testWidgets('görüşme sırasında kamera eklenir; kabulden önce açılmaz', (
      t,
    ) async {
      await open(t);
      await active(t);
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      expect(session.support.calls.last, 'add adminCam');
      // Bildirim önceden değişir: yanıt gelirken uygulama arkada olabilir.
      expect(host.calls.last, 'start Çalışma Masası PC mic cam video');
      expect(
        find.text('Bilgisayarda kabul bekleniyor: Görüntü gönder'),
        findsOneWidget,
      );
      expect(find.text('Görüntü al'), findsNothing, reason: 'tek soru');
      expect(peer.open, {SupportMedium.adminMic});

      const more = {...both, SupportMedium.adminCam};
      await event(
        t,
        const SupportMediaChanged('g1', more, added: {SupportMedium.adminCam}),
      );
      expect(peer.open, {SupportMedium.adminMic}, reason: 'teklif bekleniyor');
      await event(t, const SupportSdp('g1', 'teklif2'));
      expect(peer.open, {SupportMedium.adminMic, SupportMedium.adminCam});
      expect(peers, 1, reason: 'süren ses kesilmez');
      expect(find.text('Kameramı kapat'), findsOneWidget);
      expect(find.text('Görüntü al'), findsOneWidget);
    });

    testWidgets('sormadan ekleme: geri sayım yazar, kamera sonra açılır', (
      t,
    ) async {
      await open(t);
      await active(t);
      session.support.addIn = 5;
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      expect(find.text('5 saniye sonra açılacak: Görüntü gönder'), findsOne);
      expect(find.textContaining('kabul bekleniyor'), findsNothing);
      expect(peer.open, {SupportMedium.adminMic});
      await event(
        t,
        const SupportMediaChanged(
          'g1',
          {...both, SupportMedium.adminCam},
          added: {SupportMedium.adminCam},
        ),
      );
      expect(find.textContaining('saniye sonra açılacak'), findsNothing);

      // Sonraki ekleme sorulursa eski geri sayım yazmaz.
      session.support.addIn = null;
      await t.tap(find.text('Görüntü al'));
      await settle(t);
      expect(
        find.text('Bilgisayarda kabul bekleniyor: Görüntü al'),
        findsOneWidget,
      );
    });

    testWidgets('ret görüşmeyi bitirmez, kamera açılmaz', (t) async {
      await open(t);
      await active(t);
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      await event(
        t,
        const SupportAddDeclined('g1', {
          SupportMedium.adminCam,
        }, SupportEnd.rejected),
      );
      expect(host.calls.last, 'start Çalışma Masası PC mic');
      expect(peer.opened, {SupportMedium.adminMic});
      expect(find.text('Görüşme sürüyor'), findsOneWidget);
      expect(
        find.text('Bilgisayarda kabul edilmedi: Görüntü gönder'),
        findsOneWidget,
      );
      // Servisin hatası (ör. bekleme süresi) da isteği geri alır.
      session.support.error = const RcRemoteException('unavailable', '', {
        'reason': 'cooldown',
        'retryAfter': 21,
      });
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      expect(find.textContaining('21 saniye sonra'), findsOneWidget);
      expect(host.calls.last, 'start Çalışma Masası PC mic');
      expect(find.textContaining('kabul bekleniyor'), findsNothing);
    });

    testWidgets('kamera izni verilmezse ekleme istenmez', (t) async {
      await open(t);
      await active(t);
      host.result = SupportPermit.cameraDenied;
      await t.tap(find.text('Görüntü gönder'));
      await settle(t);
      expect(session.support.calls, isNot(contains('add adminCam')));
      expect(find.textContaining('kamera izni'), findsOneWidget);
    });

    testWidgets('canlı ekranda kutu, panel ve bağımsız bitiş', (t) async {
      final c = await open(t);
      await active(t);
      await openSection(t, DeviceSection.screen);
      await t.ensureVisible(find.text('Yayını başlat'));
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      final box = find.byType(CallBox);
      final end = find.descendant(
        of: box,
        matching: find.byTooltip('Görüşmeyi bitir'),
      );
      final video = find.byKey(const Key('screenVideo'));
      expect(end, findsOneWidget);
      // Sürüklenen kutu görüntü alanından çıkmaz.
      await t.drag(
        find.descendant(of: box, matching: find.byType(CallStatus)),
        const Offset(3000, 3000),
      );
      await settle(t);
      expect(t.getRect(video).contains(t.getRect(end).bottomRight), isTrue);
      await t.tap(
        find.descendant(
          of: box,
          matching: find.byTooltip('Görüşme seçenekleri'),
        ),
      );
      await settle(t);
      final panel = find.byKey(const Key('screenCall'));
      expect(panel, findsOneWidget);
      expect(box, findsNothing);
      expect(t.getRect(video).overlaps(t.getRect(panel)), isFalse);
      await t.tap(
        find.descendant(of: panel, matching: find.text('Görüntü al')),
      );
      await settle(t);
      expect(session.support.calls.last, 'add pcCam');
      await t.tap(find.byTooltip('Görüşme seçeneklerini gizle').last);
      await settle(t);
      expect(end, findsOneWidget);

      // Yayın kapanır, görüşme sürer.
      await t.tap(find.text('Durdur'));
      await settle(t);
      expect(box, findsNothing);
      expect(c.read(supportCallProvider)!.live, isTrue);
      expect(peer.closed, isFalse);

      // Görüşme biter, yayın sürer.
      await t.ensureVisible(find.text('Yayını başlat'));
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      await t.tap(end);
      await settle(t);
      expect(c.read(supportCallProvider)!.live, isFalse);
      expect(video, findsOneWidget);
      expect(end, findsNothing);
    });

    testWidgets('kutu dar ekranda ve büyük yazıda taşmaz', (t) async {
      await open(t);
      await active(t);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await openSection(t, DeviceSection.screen);
      await t.ensureVisible(find.text('Yayını başlat'));
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      for (final size in const [Size(360, 640), Size(640, 360)]) {
        t.view.physicalSize = size;
        await settle(t);
        expect(t.takeException(), isNull, reason: '$size');
        final end = find.byTooltip('Görüşmeyi bitir');
        expect(end.hitTestable(), findsOneWidget);
      }
    });

    testWidgets('kamera bilgisayara görüntü gönderirken görüşme istenemez', (
      t,
    ) async {
      await open(t);
      host.result = SupportPermit.cameraBusy;
      await request(t);
      expect(session.support.calls, isEmpty);
      expect(find.textContaining('Telefonu kamera yap'), findsOneWidget);
    });

    testWidgets('görüntüyü desteklemeyen bilgisayarda anahtarları görünmez', (
      t,
    ) async {
      tall(t);
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.call),
          store: FakeStore([a]),
          gateway: FakeGateway(
            sessions: [
              FakeAgentSession(capabilities: caps(extra: {Cap.supportCall})),
            ],
          ),
        ),
      );
      await settle(t);
      expect(find.text('Ses al'), findsOneWidget);
      expect(find.text('Görüntü al'), findsNothing);
    });

    testWidgets('ret nedeni yazılır, mikrofon hiç açılmaz', (t) async {
      await open(t);
      await request(t);
      await event(t, const SupportEnded('g1', SupportEnd.rejected));
      expect(find.text('Bilgisayarda kabul edilmedi'), findsOneWidget);
      expect(find.text('Görüşme iste'), findsOneWidget);
      expect(peers, 0);
      expect(host.calls.last, 'stop');
    });

    testWidgets(
      'mikrofon izni yoksa istek gitmez; yalnız ses al izin istemez',
      (t) async {
        await open(t);
        host.result = SupportPermit.micDenied;
        await request(t);
        expect(session.support.calls, isEmpty);
        expect(find.textContaining('mikrofon izni verin'), findsOneWidget);
        await t.tap(find.text('Ses gönder'));
        await settle(t);
        await request(t);
        expect(session.support.calls, ['request pcMic']);
        expect(host.calls, ['start Çalışma Masası PC']);
        await event(t, const SupportSdp('g1', 'teklif'));
        expect(peer.opened, isEmpty);
      },
    );

    testWidgets('iki ortam da kapalıyken istenemez', (t) async {
      await open(t);
      await t.tap(find.text('Ses gönder'));
      await t.tap(find.text('Ses al'));
      await settle(t);
      await request(t);
      expect(session.support.calls, isEmpty);
    });

    testWidgets('Yönetici Modu sorulur', (t) async {
      await open(t);
      session.elevation.active = false;
      await request(t);
      expect(session.support.calls, isEmpty);
      await t.enterText(find.byType(TextField), 'gizli');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t);
      expect(session.support.calls, ['request pcMic,adminMic']);
    });

    testWidgets('servisin reddettiği isteğin nedeni yazılır', (t) async {
      await open(t);
      session.support.error = const RcRemoteException('unavailable', '', {
        'reason': 'cooldown',
        'retryAfter': 21,
      });
      await request(t);
      expect(find.textContaining('21 saniye sonra'), findsOneWidget);
      session.support.error = const RcRemoteException(
        'unavailable',
        'Ekran yayını sürerken görüşme başlatılamaz',
        {'reason': 'screen_active'},
      );
      await request(t);
      expect(find.textContaining('Ekran yayını sürerken'), findsOneWidget);
      expect(host.calls, isEmpty);
    });

    testWidgets('telefonda mikrofon açılamazsa görüşme biter', (t) async {
      await open(t);
      await request(t);
      peer.broken.add(SupportMedium.adminMic);
      await event(t, const SupportSdp('g1', 'teklif'));
      expect(session.support.calls, contains('close adminMic failed'));
      await event(t, const SupportEnded('g1', SupportEnd.mediaFailed));
      expect(find.textContaining('Mikrofon ya da kamera açılamadı'), findsOne);
      expect(peer.closed, isTrue);
    });

    testWidgets('bildirimdeki Bitir ve bağlantının kopması', (t) async {
      final c = await open(t);
      await request(t);
      host.ends.add(null);
      await settle(t);
      expect(session.support.calls.last, 'end');
      await request(t);
      await event(t, const SupportSdp('g1', 'teklif'));
      await session.support.events_.close();
      await settle(t);
      expect(peer.open, isEmpty);
      expect(c.read(supportCallProvider)!.ended, SupportEnd.connection);
    });

    testWidgets('ses bağlantısı 10 saniye kopuk kalırsa biter', (t) async {
      final c = await open(t);
      await request(t);
      await event(t, const SupportSdp('g1', 'teklif'));
      peer.state_.add(PeerState.disconnected);
      await t.pump(const Duration(seconds: 5));
      peer.state_.add(PeerState.connected);
      await t.pump(const Duration(seconds: 11));
      expect(c.read(supportCallProvider)!.live, isTrue);
      peer.state_.add(PeerState.disconnected);
      await t.pump();
      await t.pump(const Duration(seconds: 11));
      expect(c.read(supportCallProvider)!.ended, SupportEnd.connectFailed);
    });
  });

  group('bilgisayar', () {
    late ElevatedFakeAdmin admin;
    late FakeSupportPeer peer;
    late FakeTray tray;
    FakeSupport support() => admin.support;

    Future<ProviderContainer> open(
      WidgetTester t, {
      Set<SupportMedium> media = both,
    }) async {
      tall(t);
      admin = ElevatedFakeAdmin();
      support().joined = SupportJoined(
        callId: 'g1',
        name: 'Telefon',
        media: media,
      );
      peer = FakeSupportPeer(support().calls);
      tray = FakeTray();
      await t.pumpWidget(
        app(
          const PcShell(settings: SizedBox()),
          store: FakeStore([]),
          admin: admin,
          tray: tray,
          supportPeer: () => peer,
        ),
      );
      await settle(t);
      return ProviderScope.containerOf(t.element(find.byType(PcShell)));
    }

    Future<void> ring(WidgetTester t) async {
      tray.call = 'BILET';
      tray.calls_.add(null);
      await settle(t);
    }

    Future<void> event(WidgetTester t, SupportEvent e) async {
      support().events_.add(e);
      await settle(t);
    }

    testWidgets('biletle katılır, bağlanır, bitince önce mikrofon kapanır', (
      t,
    ) async {
      await open(t);
      expect(peer.opened, isEmpty);
      await ring(t);
      expect(find.text('Telefon ile görüşme'), findsOneWidget);
      expect(find.text('Mikrofonunuz açık, Telefon sizi duyuyor'), findsOne);
      expect(support().calls, ['join BILET', 'offer teklif']);
      await event(t, const SupportSdp('g1', 'cevap'));
      expect(peer.accepted, 'cevap');
      peer.state_.add(PeerState.connected);
      await settle(t);
      expect(support().calls.last, 'connected');
      await event(
        t,
        const SupportStateChanged('g1', SupportState.active, both),
      );
      expect(find.text('Görüşme sürüyor'), findsOneWidget);
      await event(t, const SupportEnded('g1', SupportEnd.adminEnded));
      expect(peer.open, isEmpty);
      expect(support().calls.sublist(3), ['peer closed', 'left']);
      expect(find.text('Görüşme bitti'), findsOneWidget);
    });

    testWidgets('geçersiz biletle hiçbir şey açılmaz', (t) async {
      final c = await open(t);
      support().joined = null;
      await ring(t);
      expect(peer.opened, isEmpty);
      expect(c.read(pcSupportCallProvider), isNull);
      expect(find.byType(PcCallPage), findsNothing);
    });

    testWidgets('eklenen ortamın teklifi önceki cevabı bekler', (t) async {
      await open(t, media: {SupportMedium.adminMic});
      await ring(t);
      expect(support().calls, ['join BILET', 'offer teklif']);
      await event(
        t,
        const SupportMediaChanged(
          'g1',
          {SupportMedium.adminMic, SupportMedium.pcCam},
          added: {SupportMedium.pcCam},
        ),
      );
      expect(support().calls, hasLength(2));
      expect(peer.opened, isEmpty);
      await event(t, const SupportSdp('g1', 'cevap'));
      expect(support().calls, ['join BILET', 'offer teklif', 'offer teklif']);
      expect(peer.open, {SupportMedium.pcCam});
      expect(find.text('Kamerayı kapat'), findsOneWidget);
      await event(t, const SupportSdp('g1', 'cevap2'));
      // Kapatılıp yeniden kabul edilen ortam da yeni teklifle açılır.
      await t.tap(find.text('Kamerayı kapat'));
      await event(t, const SupportMediaChanged('g1', {SupportMedium.adminMic}));
      expect(peer.open, isEmpty);
      await event(
        t,
        const SupportMediaChanged(
          'g1',
          {SupportMedium.adminMic, SupportMedium.pcCam},
          added: {SupportMedium.pcCam},
        ),
      );
      expect(peer.open, {SupportMedium.pcCam});
    });

    testWidgets('mikrofon istenmediyse açılmaz', (t) async {
      await open(t, media: {SupportMedium.adminMic});
      await ring(t);
      expect(peer.opened, isEmpty);
      expect(find.text('Mikrofonunuz kapalı'), findsOneWidget);
      expect(find.text('Mikrofonu kapat'), findsNothing);
    });

    testWidgets('kamera yalnız listede varsa açılır, seçilir ve hatırlanır', (
      t,
    ) async {
      final c = await open(t, media: {SupportMedium.pcCam});
      await ring(t);
      expect(peer.opened, {SupportMedium.pcCam});
      expect(find.text('Kameranız açık, Telefon sizi görüyor'), findsOneWidget);
      expect(find.text('Mikrofonunuz kapalı'), findsOneWidget);
      await t.tap(find.text('Kamera seç'));
      await settle(t);
      await t.tap(find.text('USB'));
      await settle(t);
      expect(peer.camera, 'c2');
      expect(c.read(appPrefsProvider).callCamera, 'c2');
      await t.tap(find.text('Kamerayı kapat'));
      await settle(t);
      expect(peer.open, isEmpty);
      expect(support().calls.last, 'close pcCam');
    });

    testWidgets('kabul edilmeyen kamera açılmaz', (t) async {
      await open(t);
      await ring(t);
      expect(peer.opened, {SupportMedium.pcMic});
    });

    testWidgets('mikrofonu kapatma ve bitirme düğmeleri', (t) async {
      await open(t);
      await ring(t);
      await t.tap(find.text('Mikrofonu kapat'));
      await settle(t);
      expect(peer.open, isEmpty);
      expect(support().calls.last, 'close pcMic');
      await t.tap(find.text('Görüşmeyi bitir'));
      await settle(t);
      expect(support().calls, containsAllInOrder(['end user_ended', 'left']));
      expect(peer.closed, isTrue);
    });

    testWidgets('servise bağlantı kopunca mikrofon hemen kapanır', (t) async {
      final c = await open(t);
      await ring(t);
      await support().events_.close();
      await settle(t);
      expect(peer.open, isEmpty);
      expect(peer.closed, isTrue);
      expect(c.read(pcSupportCallProvider)!.ended, SupportEnd.connection);
    });

    testWidgets('mikrofon açılırken biten görüşme: kapanmadan çıkıldı denmez', (
      t,
    ) async {
      await open(t);
      peer.gate = Completer();
      await ring(t);
      await event(t, const SupportEnded('g1', SupportEnd.adminEnded));
      expect(support().calls, isNot(contains('left')));
      peer.gate!.complete();
      await settle(t);
      expect(support().calls.sublist(1), ['peer closed', 'left']);
      expect(peer.open, isEmpty);
    });

    testWidgets('mikrofon yoksa neden bildirilir', (t) async {
      await open(t, media: {SupportMedium.pcMic});
      peer.broken.add(SupportMedium.pcMic);
      await ring(t);
      expect(support().calls, ['join BILET', 'close pcMic failed']);
      await event(t, const SupportEnded('g1', SupportEnd.mediaFailed));
      expect(support().calls.last, 'left');
      expect(find.textContaining('Mikrofon ya da kamera açılamadı'), findsOne);
    });
  });

  test('sanal kamera kendiliğinden seçilmez', () {
    const all = [
      (id: 'v', name: 'Remote Control Kamera'),
      (id: 'a', name: 'Dahili'),
      (id: 'b', name: 'USB'),
    ];
    expect(pickCamera(all, null), 'a');
    expect(pickCamera(all, 'b'), 'b');
    expect(pickCamera(all, 'v'), 'v');
    expect(pickCamera(all, 'yok'), 'a');
    expect(pickCamera(const [], 'b'), isNull);
    expect(pickCamera(all.sublist(0, 1), null), isNull);
  });

  test('istemci: olaylar, istek gövdeleri ve bilinmeyen neden', () async {
    final events = StreamController<RcEvent>();
    final sent = <(String, Map<String, Object?>)>[];
    final client = SupportClient((m, p, _) async {
      sent.add((m, p));
      return switch (m) {
        'support.request' => {'callId': 'g1'},
        'support.join' => {
          'callId': 'g1',
          'name': 'Telefon',
          'media': ['adminMic', 'gelecekte'],
        },
        _ => <String, Object?>{},
      };
    }, events.stream);
    final got = client.events.toList();
    for (final (name, data) in [
      (
        'support.state',
        {
          'state': 'active',
          'media': ['pcMic'],
        },
      ),
      ('support.state', {'state': 'gelecekte'}),
      ('support.offer', {'sdp': 's'}),
      ('support.media', {'media': <String>[]}),
      ('support.ended', {'reason': 'user_ended'}),
      ('support.ended', {'reason': 'gelecekte'}),
      (
        'support.media',
        {
          'media': ['pcMic', 'pcCam'],
          'added': ['pcCam'],
        },
      ),
      (
        'support.addDeclined',
        {
          'media': ['pcCam'],
          'reason': 'timeout',
        },
      ),
      ('message.read', {'by': 'pc'}),
    ]) {
      events.add(RcEvent(name, {'callId': 'g1', ...data}));
    }
    await events.close();
    final list = await got;
    expect(list, hasLength(7));
    expect((list[5] as SupportMediaChanged).added, {SupportMedium.pcCam});
    expect((list[6] as SupportAddDeclined).reason, SupportEnd.timeout);
    await client.add('g1', {SupportMedium.pcCam});
    expect(sent.last.$1, 'support.add');
    expect(sent.last.$2, {
      'callId': 'g1',
      'media': ['pcCam'],
    });
    expect((list[0] as SupportStateChanged).media, {SupportMedium.pcMic});
    expect((list[3] as SupportEnded).reason, SupportEnd.userEnded);
    expect((list[4] as SupportEnded).reason, SupportEnd.error);
    expect(await client.request(both), 'g1');
    expect((await client.join('b')).media, {SupportMedium.adminMic});
    await client.end('g1', reason: SupportEnd.mediaFailed);
    expect(sent.last.$2, {'callId': 'g1', 'reason': 'media_failed'});
  });
}
