import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_mobile/app.dart';
import 'package:rc_mobile/download_sink_android.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory cache;
  late List<MethodCall> calls;
  late AndroidDownloadSink sink;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('rc-mobile-sink');
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AndroidDownloadSink.channel, (call) async {
          calls.add(call);
          // Kotlin tarafı aynı ad varsa "ad (1).uzantı" seçer.
          return 'Download/RemoteControl/rapor (1).pdf';
        });
    sink = AndroidDownloadSink(cacheDir: () async => cache);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AndroidDownloadSink.channel, null);
    cache.deleteSync(recursive: true);
  });

  test('partial file is in app cache and stable', () async {
    final m = DateTime.utc(2026);
    final a = await sink.partialFile('pc-1', r'C:\a.txt', 3, m);
    expect(a.path, startsWith('${cache.path}${Platform.pathSeparator}partial'));
    expect(a.parent.existsSync(), isTrue);
    expect((await sink.partialFile('pc-1', r'C:\a.txt', 3, m)).path, a.path);
  });

  test(
    'finish streams to MediaStore via channel and removes partial',
    () async {
      final part = await sink.partialFile(
        'pc-1',
        r'C:\rapor.pdf',
        3,
        DateTime.utc(2026),
      );
      part.writeAsStringSync('abc');
      final saved = await sink.finish(part, 'rapor.pdf');
      expect(calls.single.method, 'saveToDownloads');
      expect(calls.single.arguments, {'path': part.path, 'name': 'rapor.pdf'});
      expect(saved, 'Download/RemoteControl/rapor (1).pdf');
      expect(part.existsSync(), isFalse);
    },
  );

  test('klasör kanalda açılır, dosyalar alt klasörüyle kaydedilir', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AndroidDownloadSink.channel, (call) async {
          calls.add(call);
          return call.method == 'newFolder'
              ? 'Download/RemoteControl/Foto (1)'
              : 'x';
        });
    final folder = await sink.createFolder('Foto');
    expect(calls.single.arguments, {'name': 'Foto'});
    final part = await sink.partialFile('pc-1', 'a', 1, DateTime.utc(2026));
    part.writeAsStringSync('x');
    await sink.finishInFolder(part, folder, ['2026', '.Ocak'], '.a.jpg');
    expect(calls.last.method, 'saveToDownloads');
    expect(calls.last.arguments, {
      'path': part.path,
      'name': '_.a.jpg',
      'dir': 'Download/RemoteControl/Foto (1)/2026/_.Ocak',
    });
    expect(part.existsSync(), isFalse);
  });

  test('channel failure keeps partial for retry', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AndroidDownloadSink.channel, (call) async {
          throw PlatformException(code: 'save_failed', message: 'disk dolu');
        });
    final part = await sink.partialFile('pc-1', r'C:\a', 1, DateTime.utc(2026));
    part.writeAsStringSync('x');
    await expectLater(
      sink.finish(part, 'a'),
      throwsA(isA<PlatformException>()),
    );
    expect(part.existsSync(), isTrue);
  });

  test('app provides the Android download sink', () {
    final c = ProviderContainer(overrides: mobileOverrides);
    addTearDown(c.dispose);
    expect(c.read(downloadSinkProvider), isA<AndroidDownloadSink>());
  });
}
