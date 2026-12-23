import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'fake_agent.dart';

const rootsJson = {
  'separator': r'\',
  'roots': [
    {
      'path': r'C:\',
      'label': 'Yerel Disk (C:)',
      'kind': 'drive',
      'totalBytes': 512110190592,
      'freeBytes': 120034123776,
    },
    {'path': r'C:\Users\ali\Desktop', 'label': 'Masaüstü', 'kind': 'desktop'},
    {'path': r'Z:\', 'label': 'Gelecek', 'kind': 'gelecekte_eklenen'},
  ],
};

const listJson = {
  'path': r'C:\Users\ali\Belgeler',
  'entries': [
    {
      'name': 'rapor.pdf',
      'type': 'file',
      'linkTarget': null,
      'size': 184320,
      'modified': '2026-12-15T09:30:00Z',
      'hidden': false,
      'readOnly': true,
    },
    {
      'name': 'Eski',
      'type': 'link',
      'linkTarget': 'dir',
      'size': 0,
      'modified': '2025-03-10T12:00:00Z',
      'hidden': true,
      'readOnly': false,
    },
  ],
  'truncated': true,
};

void main() {
  late FakeAgent agent;
  late RcConnection conn;
  late FsClient fs;
  final requests = <RcRequest>[];
  var responses = <String, Object? Function(RcRequest)>{};

  setUp(() async {
    requests.clear();
    responses = {};
    agent = await FakeAgent.start((r, c) {
      requests.add(r);
      final f = responses[r.method];
      if (f == null) return <String, Object?>{};
      return f(r);
    });
    conn = await RcConnection.connect(
      host: '127.0.0.1',
      port: agent.port,
      pinnedFingerprint: agent.fingerprint,
    );
    fs = FsClient(conn);
  });
  tearDown(() async {
    await conn.close();
    await agent.close();
  });

  test('roots: ayırıcı, türler, bilinmeyen tür other', () async {
    responses['fs.roots'] = (_) => rootsJson;
    final r = await fs.roots();
    expect(r.separator, r'\');
    expect(r.roots, hasLength(3));
    expect(r.roots[0].kind, FsRootKind.drive);
    expect(r.roots[0].totalBytes, 512110190592);
    expect(r.roots[1].kind, FsRootKind.desktop);
    expect(r.roots[1].freeBytes, isNull);
    expect(r.roots[2].kind, FsRootKind.other);
    expect(requests.single.params, isEmpty);
  });

  test('list: parametreler ve girdiler', () async {
    responses['fs.list'] = (_) => listJson;
    final l = await fs.list(r'C:\Users\ali\Belgeler', showHidden: true);
    expect(requests.single.params, {
      'path': r'C:\Users\ali\Belgeler',
      'showHidden': true,
    });
    expect(l.path, r'C:\Users\ali\Belgeler');
    expect(l.truncated, isTrue);
    final pdf = l.entries[0];
    expect(pdf.type, FsEntryType.file);
    expect(pdf.size, 184320);
    expect(pdf.modified, DateTime.utc(2026, 12, 15, 9, 30));
    expect(pdf.readOnly, isTrue);
    expect(pdf.isDir, isFalse);
    final link = l.entries[1];
    expect(link.type, FsEntryType.link);
    expect(link.linkTarget, FsEntryType.dir);
    expect(link.isDir, isTrue);
    expect(link.hidden, isTrue);
  });

  test('search: parametreler, tam yollar ve sınır', () async {
    responses['fs.search'] = (_) => {
      'entries': [
        {
          'name': 'a.txt',
          'type': 'file',
          'linkTarget': null,
          'size': 3,
          'modified': '2026-12-15T09:30:00Z',
          'hidden': false,
          'readOnly': false,
          'path': r'C:\x\a.txt',
        },
      ],
      'truncated': true,
    };
    final r = await fs.search('a', path: r'C:\x');
    expect(requests.single.params, {
      'path': r'C:\x',
      'query': 'a',
      'showHidden': false,
    });
    expect(r.entries.single.path, r'C:\x\a.txt');
    expect(r.truncated, isTrue);

    // Bütün bilgisayar: path hiç gönderilmez.
    await fs.search('a', showHidden: true);
    expect(requests.last.params, {'query': 'a', 'showHidden': true});
  });

  test('list: showHidden varsayılan false', () async {
    responses['fs.list'] = (_) => {
      'path': r'C:\',
      'entries': [],
      'truncated': false,
    };
    await fs.list(r'C:\');
    expect(requests.single.params['showHidden'], isFalse);
  });

  test('stat, mkdir, rename', () async {
    responses['fs.stat'] = (_) => {
      ...(listJson['entries']! as List).first as Map<String, Object?>,
      'path': r'C:\x\rapor.pdf',
    };
    responses['fs.rename'] = (_) => {'path': r'C:\x\yeni.pdf'};
    final e = await fs.stat(r'C:\x\rapor.pdf');
    expect(e.name, 'rapor.pdf');
    expect(e.path, r'C:\x\rapor.pdf');
    await fs.mkdir(r'C:\x\Yeni');
    expect(requests.last.params, {'path': r'C:\x\Yeni'});
    expect(await fs.rename(r'C:\x\rapor.pdf', 'yeni.pdf'), r'C:\x\yeni.pdf');
    expect(requests.last.params, {
      'path': r'C:\x\rapor.pdf',
      'newName': 'yeni.pdf',
    });
  });

  test('delete: yol başına sonuç', () async {
    responses['fs.delete'] = (_) => {
      'results': [
        {'path': r'C:\a', 'ok': true},
        {'path': r'C:\b', 'ok': false, 'code': 'permission_denied'},
      ],
    };
    final r = await fs.delete([r'C:\a', r'C:\b'], permanent: true);
    expect(requests.single.params, {
      'paths': [r'C:\a', r'C:\b'],
      'permanent': true,
    });
    expect(r[0].ok, isTrue);
    expect(r[0].code, isNull);
    expect(r[1].ok, isFalse);
    expect(r[1].code, RcErrorCode.permissionDenied);
  });

  test('delete: oturum yok → RcNoSessionException', () async {
    responses['fs.delete'] = (_) => throw FakeError(
      'unavailable',
      'Kullanıcı oturumu açık değil',
      {'reason': 'no_session'},
    );
    await expectLater(
      fs.delete([r'C:\a']),
      throwsA(isA<RcNoSessionException>()),
    );
    expect(requests.single.params['permanent'], isFalse);
  });

  test('diğer unavailable RcNoSessionException değil', () async {
    responses['fs.list'] = (_) => throw FakeError('unavailable', 'meşgul');
    await expectLater(
      fs.list(r'C:\'),
      throwsA(
        allOf(isA<RcRemoteException>(), isNot(isA<RcNoSessionException>())),
      ),
    );
  });

  test('yeni hata kodları aynen gelir', () async {
    responses['fs.list'] = (_) => throw FakeError('not_found', 'yok');
    responses['fs.mkdir'] = (_) => throw FakeError('conflict', 'var');
    await expectLater(
      fs.list(r'C:\yok'),
      throwsA(
        isA<RcRemoteException>().having(
          (e) => e.code,
          'code',
          RcErrorCode.notFound,
        ),
      ),
    );
    await expectLater(
      fs.mkdir(r'C:\var'),
      throwsA(
        isA<RcRemoteException>().having(
          (e) => e.code,
          'code',
          RcErrorCode.conflict,
        ),
      ),
    );
  });

  test('yanlış tipli yanıt → RcProtocolMismatchException', () async {
    responses['fs.list'] = (_) => {
      'path': r'C:\',
      'entries': [
        {
          'name': 'a',
          'type': 'bilinmeyen',
          'size': 0,
          'modified': '2026-01-01T00:00:00Z',
          'hidden': false,
          'readOnly': false,
        },
      ],
      'truncated': false,
    };
    responses['fs.roots'] = (_) => {'separator': r'\', 'roots': 'liste değil'};
    await expectLater(
      fs.list(r'C:\'),
      throwsA(isA<RcProtocolMismatchException>()),
    );
    await expectLater(fs.roots(), throwsA(isA<RcProtocolMismatchException>()));
  });

  test('join: ayırıcıya göre', () async {
    expect(fs.join(r'C:\', 'a'), r'C:\a');
    expect(fs.join(r'C:\x', 'a'), r'C:\x\a');
    expect(fs.join(r'C:\x\', 'a'), r'C:\x\a');
    expect(fs.join('/storage/emulated/0', 'a'), '/storage/emulated/0/a');
    expect(fs.join('/', 'a'), '/a');
    responses['fs.roots'] = (_) => {'separator': '/', 'roots': []};
    await fs.roots();
    expect(fs.join('/sd', 'b'), '/sd/b');
  });
}
