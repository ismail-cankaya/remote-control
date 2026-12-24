import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/download_sink_windows.dart';

void main() {
  late Directory tmp;
  late Directory downloads;
  late WindowsDownloadSink sink;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('rc-desktop-sink');
    downloads = Directory('${tmp.path}\\İndirilenler')..createSync();
    sink = WindowsDownloadSink(
      partialRoot: Directory('${tmp.path}\\partial'),
      downloads: () async => downloads,
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('partial file lives under partial root and is stable', () async {
    final m = DateTime.utc(2026, 1, 1);
    final a = await sink.partialFile('pc-1', r'C:\a.txt', 10, m);
    expect(a.parent.path, '${tmp.path}\\partial');
    expect(a.parent.existsSync(), isTrue);
    expect((await sink.partialFile('pc-1', r'C:\a.txt', 10, m)).path, a.path);
  });

  test('finish moves into Downloads and avoids name clash', () async {
    File('${downloads.path}\\rapor.pdf').writeAsStringSync('eski');
    final part = await sink.partialFile(
      'pc-1',
      r'C:\rapor.pdf',
      3,
      DateTime.utc(2026),
    );
    part.writeAsStringSync('yen');
    final saved = await sink.finish(part, 'rapor.pdf');
    expect(saved, '${downloads.path}\\rapor (1).pdf');
    expect(File(saved).readAsStringSync(), 'yen');
    expect(part.existsSync(), isFalse);
    expect(File('${downloads.path}\\rapor.pdf').readAsStringSync(), 'eski');
  });

  test('ad indirme klasörünün dışına çıkaramaz', () async {
    for (final (name, safe) in [
      (r'..\Startup\a.bat', '.._Startup_a.bat'),
      (r'x\..\..\Startup\a.bat', 'x_.._.._Startup_a.bat'),
      ('../a.txt', '.._a.txt'),
    ]) {
      final part = await sink.partialFile('pc-1', name, 3, DateTime.utc(2026));
      part.writeAsStringSync('abc');
      expect(await sink.finish(part, name), '${downloads.path}\\$safe');
      expect(
        await sink.createFolder(name),
        '${downloads.path}\\$safe'.replaceFirst(safe, '$safe (1)'),
      );
    }
  });

  test('klasör: yeni ad, alt klasörler ve aynı adlı dosya', () async {
    Directory('${downloads.path}\\v1.2').createSync();
    final folder = await sink.createFolder('v1.2');
    expect(folder, '${downloads.path}\\v1.2 (1)');
    expect(Directory(folder).existsSync(), isTrue);
    for (final text in ['bir', 'iki']) {
      final part = await sink.partialFile(
        'pc-1',
        'C:\\$text',
        3,
        DateTime.utc(2026),
      );
      part.writeAsStringSync(text);
      await sink.finishInFolder(part, folder, ['alt', 'derin'], 'a.txt');
      expect(part.existsSync(), isFalse);
    }
    final sub = '$folder\\alt\\derin';
    expect(File('$sub\\a.txt').readAsStringSync(), 'bir');
    expect(File('$sub\\a (1).txt').readAsStringSync(), 'iki');
  });

  test('klasör indirme sırasında silinirse yeniden oluşturulmaz', () async {
    final folder = await sink.createFolder('Belgeler');
    Directory(folder).deleteSync();
    final part = await sink.partialFile('pc-1', 'x', 1, DateTime.utc(2026));
    part.writeAsStringSync('x');
    await expectLater(
      sink.finishInFolder(part, folder, ['alt'], 'x'),
      throwsA(isA<FileSystemException>()),
    );
    expect(Directory(folder).existsSync(), isFalse);
    expect(part.existsSync(), isTrue);
  });

  group('seçilen klasör', () {
    String? custom;
    late File part;
    setUp(() async {
      sink = WindowsDownloadSink(
        partialRoot: Directory('${tmp.path}\\partial'),
        downloads: () async => downloads,
        customDir: () => custom,
      );
      part = await sink.partialFile('pc-1', r'C:\a.txt', 3, DateTime.utc(2026));
      part.writeAsStringSync('yen');
    });

    test('dosya oraya taşınır', () async {
      custom = (Directory('${tmp.path}\\Özel')..createSync()).path;
      final saved = await sink.finish(part, 'a.txt');
      expect(saved, '$custom\\a.txt');
      expect(File(saved).readAsStringSync(), 'yen');
      expect(part.existsSync(), isFalse);
    });

    test(r'yolu \ ile biten klasör: yolda çift ayırıcı olmaz', () async {
      custom = (Directory('${tmp.path}\\Ozel\\')..createSync()).path;
      final saved = await sink.finish(part, 'a.txt');
      expect(saved, '${custom}a.txt');
      expect(File(saved).readAsStringSync(), 'yen');
    });

    test('klasör artık yoksa İndirilenler; yeniden oluşturulmaz', () async {
      custom = '${tmp.path}\\silindi';
      final saved = await sink.finish(part, 'a.txt');
      expect(saved, '${downloads.path}\\a.txt');
      expect(File(saved).readAsStringSync(), 'yen');
      expect(Directory(custom!).existsSync(), isFalse);
    });

    test('klasör de oraya açılır', () async {
      custom = (Directory('${tmp.path}\\Özel')..createSync()).path;
      expect(await sink.createFolder('Foto'), '$custom\\Foto');
      custom = '${tmp.path}\\silindi';
      expect(await sink.createFolder('Foto'), '${downloads.path}\\Foto');
    });

    test('klasöre yazılamıyorsa İndirilenler', () async {
      // Klasörün yerinde dosya var: taşıma ve kopyalama başarısız olur.
      custom = (File('${tmp.path}\\dosya')..createSync()).path;
      final saved = await sink.finish(part, 'a.txt');
      expect(saved, '${downloads.path}\\a.txt');
    });
  });
}
