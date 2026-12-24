import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart';

void main() {
  final a = agent('pc-1');
  const both = {SupportMedium.pcMic, SupportMedium.adminMic};

  group('kumanda', () {
    late FakeAgentSession session;
    late FakeSupportPeer peer;
    late FakeSupportHost host;
    late int peers;

    Future<ProviderContainer> open(WidgetTester t) async {
      tall(t);
      session = FakeAgentSession(
        capabilities: caps(extra: {Cap.supportCall, Cap.adminElevation}),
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
      expect(peer.mic, isTrue);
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
      expect(peer.mic, isFalse);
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
        host.allowed = false;
        await request(t);
        expect(session.support.calls, isEmpty);
        expect(find.textContaining('mikrofon izni verin'), findsOneWidget);
        await t.tap(find.text('Ses gönder'));
        await settle(t);
        await request(t);
        expect(session.support.calls, ['request pcMic']);
        expect(host.calls, ['start Çalışma Masası PC sound']);
        await event(t, const SupportSdp('g1', 'teklif'));
        expect(peer.micOpened, 0);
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
      peer.error = 'meşgul';
      await event(t, const SupportSdp('g1', 'teklif'));
      expect(session.support.calls.last, 'end');
      expect(find.textContaining('Mikrofon açılamadı'), findsOneWidget);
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
      expect(peer.mic, isFalse);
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
          const PcShell(thisDevice: SizedBox(), settings: SizedBox()),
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
      expect(peer.micOpened, 0);
      await ring(t);
      expect(find.text('Telefon ile görüşme'), findsOneWidget);
      expect(find.text('Mikrofonunuz açık; Telefon sizi duyuyor'), findsOne);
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
      expect(peer.mic, isFalse);
      expect(support().calls.sublist(3), ['peer closed', 'left']);
      expect(find.text('Görüşme bitti'), findsOneWidget);
    });

    testWidgets('geçersiz biletle hiçbir şey açılmaz', (t) async {
      final c = await open(t);
      support().joined = null;
      await ring(t);
      expect(peer.micOpened, 0);
      expect(c.read(pcSupportCallProvider), isNull);
      expect(find.byType(PcCallPage), findsNothing);
    });

    testWidgets('mikrofon istenmediyse açılmaz', (t) async {
      await open(t, media: {SupportMedium.adminMic});
      await ring(t);
      expect(peer.micOpened, 0);
      expect(find.text('Mikrofonunuz kapalı'), findsOneWidget);
      expect(find.text('Mikrofonu kapat'), findsNothing);
    });

    testWidgets('mikrofonu kapatma ve bitirme düğmeleri', (t) async {
      await open(t);
      await ring(t);
      await t.tap(find.text('Mikrofonu kapat'));
      await settle(t);
      expect(peer.mic, isFalse);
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
      expect(peer.mic, isFalse);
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
      expect(peer.mic, isFalse);
    });

    testWidgets('mikrofon yoksa neden bildirilir', (t) async {
      await open(t);
      peer.error = 'yok';
      await ring(t);
      expect(support().calls, containsAllInOrder(['end media_failed', 'left']));
      expect(find.textContaining('Mikrofon açılamadı'), findsOneWidget);
    });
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
      ('message.read', {'by': 'pc'}),
    ]) {
      events.add(RcEvent(name, {'callId': 'g1', ...data}));
    }
    await events.close();
    final list = await got;
    expect(list, hasLength(5));
    expect((list[0] as SupportStateChanged).media, {SupportMedium.pcMic});
    expect((list[3] as SupportEnded).reason, SupportEnd.userEnded);
    expect((list[4] as SupportEnded).reason, SupportEnd.error);
    expect(await client.request(both), 'g1');
    expect((await client.join('b')).media, {SupportMedium.adminMic});
    await client.end('g1', reason: SupportEnd.mediaFailed);
    expect(sent.last.$2, {'callId': 'g1', 'reason': 'media_failed'});
  });
}
