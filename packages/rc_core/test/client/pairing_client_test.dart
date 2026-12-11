import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

Uint8List hexBytes(String h) => Uint8List.fromList([
  for (var i = 0; i < h.length; i += 2)
    int.parse(h.substring(i, i + 2), radix: 16),
]);

void main() {
  late FakeAgent agent;
  tearDown(() => agent.close());

  test('QR eşleştirme', () async {
    agent = await FakeAgent.start((r, c) {
      switch (r.method) {
        case 'hello':
          return helloResult();
        case 'pairing.claim':
          expect(r.params['secret'], 'S' * 43);
          expect(r.params['clientId'], me.clientId);
          return {
            'token': 'T' * 43,
            'deviceId': 'agent-1',
            'deviceName': 'Çalışma Masası PC',
          };
      }
      throw FakeError('unknown_method', r.method);
    });
    final u = PairingUri.parse(
      'rcontrol://pair?v=1&host=127.0.0.1&port=${agent.port}&id=agent-1'
      '&fp=${agent.fingerprint}&s=${'S' * 43}&name=PC',
    );
    final a = await pairWithQr(u, me);
    expect(a.token, 'T' * 43);
    expect(a.fingerprint, agent.fingerprint);
    expect(a.name, 'Çalışma Masası PC');
    expect(a.host, '127.0.0.1');
    expect(
      PairedAgent.fromJson(
        jsonDecode(jsonEncode(a.toJson())) as Map<String, Object?>,
      ).token,
      a.token,
    );
  });

  test('QR URI başka parmak izi taşıyorsa bağlanılmaz', () async {
    agent = await FakeAgent.start((r, c) => helloResult());
    final u = PairingUri.parse(
      'rcontrol://pair?v=1&host=127.0.0.1&port=${agent.port}&id=agent-1'
      '&fp=${fingerprintOf('other')}&s=${'S' * 43}&name=PC',
    );
    await expectLater(
      pairWithQr(u, me),
      throwsA(isA<RcPinMismatchException>()),
    );
  });

  // Ajan tarafı: sabit Na; SAS'ı kendi parmak iziyle hesaplar.
  final na = Uint8List.fromList(List.generate(32, (i) => i));
  String? agentSas;

  FakeHandler sasAgent({bool badCommit = false, bool dropOnConfirm = false}) =>
      (r, c) {
        switch (r.method) {
          case 'hello':
            return helloResult();
          case 'pairing.begin':
            if (r.params['code'] != '123456') {
              throw FakeError('unauthorized', 'yanlış', {
                'remainingAttempts': 4,
              });
            }
            final commit = computeCommitment(badCommit ? Uint8List(32) : na);
            return {'commitment': base64Url.encode(commit).replaceAll('=', '')};
          case 'pairing.reveal':
            final nc = base64Url.decode(
              base64Url.normalize(r.params['nonce'] as String),
            );
            agentSas = computeSas(
              na: na,
              nc: nc,
              fingerprint: hexBytes(agent.fingerprint),
              clientId: me.clientId,
            );
            return {'nonce': base64Url.encode(na).replaceAll('=', '')};
          case 'pairing.confirm':
            if (dropOnConfirm) {
              c.drop();
              return Completer<Object?>().future;
            }
            return {
              'token': 'K' * 43,
              'deviceId': 'agent-1',
              'deviceName': 'Çalışma Masası PC',
            };
        }
        throw FakeError('unknown_method', r.method);
      };

  test('SAS akışı: iki tarafın kodu aynı, onayla token', () async {
    agent = await FakeAgent.start(sasAgent());
    final p = await SasPairing.begin(
      host: '127.0.0.1',
      port: agent.port,
      code: '123456',
      me: me,
    );
    expect(p.sas, hasLength(6));
    expect(p.sas, agentSas);
    expect(p.fingerprint, agent.fingerprint);
    final a = await p.confirm();
    expect(a.token, 'K' * 43);
    expect(a.fingerprint, agent.fingerprint);
  });

  test('yanlış kod kalan deneme ile RcRemoteException', () async {
    agent = await FakeAgent.start(sasAgent());
    await expectLater(
      SasPairing.begin(
        host: '127.0.0.1',
        port: agent.port,
        code: '000000',
        me: me,
      ),
      throwsA(
        isA<RcRemoteException>().having((e) => e.remainingAttempts, 'kalan', 4),
      ),
    );
  });

  test('taahhüt uyuşmazlığı', () async {
    agent = await FakeAgent.start(sasAgent(badCommit: true));
    await expectLater(
      SasPairing.begin(
        host: '127.0.0.1',
        port: agent.port,
        code: '123456',
        me: me,
      ),
      throwsA(
        isA<RcPairingException>().having(
          (e) => e.reason,
          'reason',
          'commitment',
        ),
      ),
    );
  });

  test('eşleştirme ortasında bağlantı kopması', () async {
    agent = await FakeAgent.start(sasAgent(dropOnConfirm: true));
    final p = await SasPairing.begin(
      host: '127.0.0.1',
      port: agent.port,
      code: '123456',
      me: me,
    );
    await expectLater(p.confirm(), throwsA(isA<RcConnectionClosedException>()));
  });

  test('connectPaired: iptal edilmiş token', () async {
    agent = await FakeAgent.start((r, c) => helloResult(tokenRejected: true));
    final a = PairedAgent(
      deviceId: 'agent-1',
      name: 'PC',
      host: '127.0.0.1',
      port: agent.port,
      fingerprint: agent.fingerprint,
      token: 'x',
    );
    await expectLater(
      connectPaired(a, me),
      throwsA(
        isA<RcPairingException>().having((e) => e.reason, 'reason', 'revoked'),
      ),
    );
  });

  test('connectPaired + deviceInfo', () async {
    agent = await FakeAgent.start((r, c) {
      if (r.method == 'hello') {
        expect(r.params['token'], 'tok');
        return helloResult(paired: true);
      }
      return {
        'deviceId': 'agent-1',
        'deviceName': 'Çalışma Masası PC',
        'platform': 'windows',
        'osVersion': 'Windows 11 Pro (26200)',
        'appVersion': '0.1.0',
      };
    });
    final a = PairedAgent(
      deviceId: 'agent-1',
      name: 'PC',
      host: '127.0.0.1',
      port: agent.port,
      fingerprint: agent.fingerprint,
      token: 'tok',
    );
    final c = await connectPaired(a, me);
    final info = await deviceInfo(c);
    expect(info.osVersion, 'Windows 11 Pro (26200)');
    expect(info.deviceName, 'Çalışma Masası PC');
    await c.close();
  });
}
