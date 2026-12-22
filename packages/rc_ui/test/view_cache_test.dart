import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  test(
    'türler: fotoğraf ve video burada, program engelli, diğerleri uygulamada',
    () {
      expect(openKindOf('Tatil.JPG'), OpenKind.image);
      expect(openKindOf('film.mp4'), OpenKind.video);
      for (final n in [
        'ödev.docx',
        'a.pdf',
        'not.txt',
        'ses.mp3',
        'x',
        'c.dwg',
      ]) {
        expect(openKindOf(n), OpenKind.external, reason: n);
      }
      for (final n in [
        'kur.EXE',
        'kur.exe.',
        'rapor.pdf.lnk',
        'a.msi',
        'b.ps1',
        'c.bat',
        'makro.xlsm',
        'uygulama.apk',
      ]) {
        expect(openKindOf(n), OpenKind.blocked, reason: n);
      }
    },
  );

  group('önbellek', () {
    late Directory root;
    late DateTime now;
    late ViewCache cache;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('rc-view');
      now = DateTime.now();
      cache = ViewCache(() async => root, now: () => now);
    });
    tearDown(() => root.delete(recursive: true));

    Future<File> put(String name, {String device = 'pc', int size = 3}) async {
      final f = await cache.file(
        device,
        'C:\\$name',
        name,
        size,
        DateTime(2026),
      );
      await f.writeAsBytes(List.filled(size, 1));
      await cache.touch(f);
      return f;
    }

    test('aynı dosya aynı yerde; değişen dosya ve başka cihaz ayrı', () async {
      final a = await put('a.docx');
      expect((await put('a.docx')).path, a.path);
      expect((await put('a.docx', size: 4)).path, isNot(a.path));
      expect((await put('a.docx', device: 'pc-2')).path, isNot(a.path));
      expect(a.uri.pathSegments.last, 'a.docx');
      expect(await cache.hit(a, 3), isTrue);
      expect(await cache.hit(a, 9), isFalse);
      expect(await cache.hit(File('${a.path}x'), 3), isFalse);
    });

    test('1 gün dolunca silinir; açmak süreyi yeniler', () async {
      final eski = await put('eski.pdf');
      final yeni = await put('yeni.pdf');
      now = now.add(const Duration(hours: 23));
      await cache.clean();
      expect(await eski.exists(), isTrue);
      expect(await cache.hit(yeni, 3), isTrue);
      now = now.add(const Duration(hours: 2));
      await cache.clean();
      expect(await eski.parent.exists(), isFalse);
      expect(await yeni.exists(), isTrue);
    });

    test('kendi oluşturmadığı hiçbir şeyi silmez', () async {
      final f = File('${root.path}/belge.txt')..writeAsStringSync('x');
      final d = File('${root.path}/klasör/b.txt')..createSync(recursive: true);
      now = now.add(const Duration(days: 30));
      await cache.clean();
      expect(await f.exists(), isTrue);
      expect(await d.exists(), isTrue);
    });

    test('klasör yoksa hata vermez', () async {
      await ViewCache(() async => Directory('${root.path}/yok')).clean();
    });
  });

  test('yerel ad güvenli', () {
    expect(safeLocalName(r'..\..\a:b?.docx'), '.._.._a_b_.docx');
    expect(safeLocalName('CON.txt'), '_CON.txt');
    expect(safeLocalName('rapor. '), 'rapor');
    expect(safeLocalName('...'), '_');
  });
}
