import 'dart:convert';
import 'dart:io';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

Object? _vector(String name) =>
    ((jsonDecode(
          File('../../protocol/vectors/valid/$name.json').readAsStringSync(),
        ) as Map)['message']
        as Map)['result'];

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  group('ayrıştırma', () {
    test('app_list_result', () {
      final l = AppList.fromJson(_vector('app_list_result'));
      expect(l.ready, isTrue);
      expect(l.apps.map((a) => a.name), [
        'Hesap Makinesi',
        'Google Chrome',
        'Dota 2',
      ]);
      expect(l.apps.last.source, AppSource.steam);
    });

    test('app.list: bozuk ve yinelenen kayıt atlanır, bilinmeyen kaynak', () {
      final l = AppList.fromJson({
        'ready': false,
        'apps': [
          {'id': 'a', 'name': 'A', 'source': 'gog'},
          {'id': 'a', 'name': 'A2', 'source': 'start'},
          {'id': '', 'name': 'boş'},
          {'id': 'b', 'name': 3},
          7,
        ],
      });
      expect(l.ready, isFalse);
      expect(l.apps.single.name, 'A');
      expect(l.apps.single.source, AppSource.other);
    });

    test('app.list: en çok 2000; yanlış biçim tipli hata', () {
      final l = AppList.fromJson({
        'ready': true,
        'apps': [
          for (var i = 0; i < 2100; i++) {'id': '$i', 'name': 'x'},
        ],
      });
      expect(l.apps, hasLength(2000));
      for (final bad in [
        {'apps': <Object?>[]},
        {'ready': true, 'apps': 1},
        3,
      ]) {
        expect(
          () => AppList.fromJson(bad),
          throwsA(isA<RcProtocolMismatchException>()),
        );
      }
    });

    test('simgeler: PNG, simgesi yok, bozuk', () {
      final m = parseAppIcons({
        'icons': {
          'a': _png,
          'b': null,
          'c': '%%',
          'd': base64Encode([1, 2]),
        },
      });
      expect(m['a'], isNotEmpty);
      expect(m.keys, ['a', 'b', 'c', 'd']);
      expect([m['b'], m['c'], m['d']], [null, null, null]);
    });

    test('window_list_result', () {
      final w = WindowInfo.listFromJson(_vector('window_list_result'));
      expect(w.first.active, isTrue);
      expect(w.first.appId, 'start:Word');
      expect(w.last.minimized, isTrue);
      expect(w.last.appId, isNull);
      expect(
        () => WindowInfo.listFromJson({'windows': null}),
        throwsA(isA<RcProtocolMismatchException>()),
      );
      expect(
        WindowInfo.listFromJson({
          'windows': [
            {'title': 'kimliksiz'},
            {'id': 'x', 'title': ''},
          ],
        }).single.app,
        '',
      );
    });
  });

  test('metot adları ve parametreler; uzak hata tipli', () async {
    final requests = <(String, Object?)>[];
    final agent = await FakeAgent.start((r, c) {
      requests.add((r.method, r.params));
      return switch (r.method) {
        'app.list' => {'ready': true, 'apps': <Object?>[]},
        'app.icons' => {'icons': <String, Object?>{}},
        'window.list' => {'windows': <Object?>[]},
        'window.activate' => throw FakeError('permission_denied', 'izin yok', {
          'reason': 'elevated_window',
        }),
        _ => <String, Object?>{},
      };
    });
    final conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    addTearDown(() async {
      await conn.close();
      await agent.close();
    });
    final pc = PcControl(conn);
    await pc.apps();
    await pc.apps(refresh: true);
    await pc.appIcons(['a', 'b']);
    await pc.launchApp('a');
    await pc.windows();
    await pc.closeWindow('w');
    await expectLater(
      pc.activateWindow('w'),
      throwsA(
        isA<RcRemoteException>().having(
          (e) => e.reason,
          'reason',
          'elevated_window',
        ),
      ),
    );
    expect(requests, hasLength(7));
    expect(requests.map((r) => r.$1), [
      'app.list',
      'app.list',
      'app.icons',
      'app.launch',
      'window.list',
      'window.close',
      'window.activate',
    ]);
    expect(requests[1].$2, {'refresh': true});
    expect(requests[2].$2, {
      'ids': ['a', 'b'],
    });
    expect(requests[3].$2, {'id': 'a'});
    expect(() => pc.appIcons([]), throwsArgumentError);
    expect(
      () => pc.appIcons([for (var i = 0; i < 25; i++) '$i']),
      throwsArgumentError,
    );
  });
}
