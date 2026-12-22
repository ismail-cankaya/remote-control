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

    test('klasöre yazılamıyorsa İndirilenler', () async {
      // Klasörün yerinde dosya var: taşıma ve kopyalama başarısız olur.
      custom = (File('${tmp.path}\\dosya')..createSync()).path;
      final saved = await sink.finish(part, 'a.txt');
      expect(saved, '${downloads.path}\\a.txt');
    });
  });
}
