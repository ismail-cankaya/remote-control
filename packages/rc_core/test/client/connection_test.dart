import 'dart:async';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

void main() {
  late FakeAgent agent;
  tearDown(() => agent.close());

  FutureOr<Object?> echo(RcRequest r, FakeConn c) {
    if (r.method == 'never') return Completer<Object?>().future;
    if (r.method == 'fail') {
      throw FakeError('unauthorized', 'yanlış kod', {'remainingAttempts': 3});
    }
    if (r.method == 'emit') c.event('test.event', {'n': 1});
    if (r.method == 'drop') {
      c.drop();
      return Completer<Object?>().future;
    }
    return {'method': r.method, 'params': r.params};
  }

  test('pinned match', () async {
    agent = await FakeAgent.start(echo);
    final c = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    expect(c.peerFingerprint, agent.fingerprint);
    expect(await c.request('a.b', {'x': 'ğüş'}), {
      'method': 'a.b',
      'params': {'x': 'ğüş'},
    });
    await c.close();
  });

  test('pin mismatch throws RcPinMismatchException', () async {
    agent = await FakeAgent.start(echo, cert: 'other');
    final expected = fingerprintOf('test');
    await expectLater(
      RcConnection.connect(
        host: '127.0.0.1',
        port: agent.port,
        pinnedFingerprint: expected,
      ),
      throwsA(
        isA<RcPinMismatchException>()
            .having((e) => e.expected, 'expected', expected)
            .having((e) => e.actual, 'actual', agent.fingerprint),
      ),
    );
  });

  test('unpinned records fingerprint', () async {
    agent = await FakeAgent.start(echo);
    final c = await RcConnection.connect(host: '127.0.0.1', port: agent.port);
    expect(c.peerFingerprint, agent.fingerprint);
    await c.close();
  });

  test('request timeout', () async {
    agent = await FakeAgent.start(echo);
    final c = await RcConnection.connect(host: '127.0.0.1', port: agent.port);
    await expectLater(
      c.requestWithTimeout(
        'never',
        const {},
        const Duration(milliseconds: 200),
      ),
      throwsA(isA<RcTimeoutException>()),
    );
    await c.close();
  });

  test('pending requests fail on close', () async {
    agent = await FakeAgent.start(echo);
    final c = await RcConnection.connect(host: '127.0.0.1', port: agent.port);
    await expectLater(
      c.request('drop'),
      throwsA(isA<RcConnectionClosedException>()),
    );
    expect(c.isClosed, isTrue);
    await expectLater(
      c.request('a'),
      throwsA(isA<RcConnectionClosedException>()),
    );
  });

  test('remote error mapped', () async {
    agent = await FakeAgent.start(echo);
    final c = await RcConnection.connect(host: '127.0.0.1', port: agent.port);
    await expectLater(
      c.request('fail'),
      throwsA(
        isA<RcRemoteException>()
            .having((e) => e.code, 'code', 'unauthorized')
            .having((e) => e.remainingAttempts, 'remainingAttempts', 3),
      ),
    );
    await c.close();
  });

  test('events are delivered', () async {
    agent = await FakeAgent.start(echo);
    final c = await RcConnection.connect(host: '127.0.0.1', port: agent.port);
    final ev = c.events.first;
    await c.request('emit');
    expect((await ev).event, 'test.event');
    await c.close();
  });

  test('unreachable host fails within timeout', () async {
    agent = await FakeAgent.start(echo);
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = s.port;
    await s.close();
    final sw = Stopwatch()..start();
    await expectLater(
      RcConnection.connect(
        host: '127.0.0.1',
        port: port,
        timeout: const Duration(seconds: 2),
      ),
      throwsA(isA<RcUnreachableException>()),
    );
    expect(sw.elapsed, lessThan(const Duration(seconds: 11)));
  });
}
