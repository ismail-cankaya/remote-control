import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/desktop_shell_windows.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rc/desktop_shell');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late WindowsDesktopShell shell;
  Object? Function(MethodCall) reply = (_) => null;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      return reply(c);
    });
    shell = WindowsDesktopShell();
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> fromNative(String method, [Object? args]) =>
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  test('startCapture kodları gönderir ve sonucu döner', () async {
    reply = (_) => true;
    expect(await shell.startCapture([0x1E, 0x11D]), isTrue);
    expect(calls.single.method, 'startCapture');
    expect(calls.single.arguments, {
      'codes': [0x1E, 0x11D],
    });
    reply = (_) => false;
    expect(await shell.startCapture([0x1E]), isFalse);
  });

  test('kanal hatasında startCapture false', () async {
    reply = (_) => throw PlatformException(code: 'x');
    expect(await shell.startCapture([0x1E]), isFalse);
    messenger.setMockMethodCallHandler(channel, null); // yerel taraf yok
    expect(await shell.startCapture([0x1E]), isFalse);
  });

  test('stopCapture ve setFullscreen', () async {
    reply = (_) => null;
    await shell.stopCapture();
    await shell.setFullscreen(true);
    await shell.setFullscreen(false);
    expect(calls.map((c) => c.method), [
      'stopCapture',
      'setFullscreen',
      'setFullscreen',
    ]);
    expect(calls.map((c) => c.arguments), [
      null,
      {'on': true},
      {'on': false},
    ]);
  });

  test('günlük dışa aktarma: yol gider, sonuç adıyla döner', () async {
    for (final r in LogExportResult.values) {
      reply = (_) => r.name;
      expect(await shell.exportLogs(r'C:\a b\g.zip'), r);
    }
    expect(calls.first.method, 'exportLogs');
    expect(calls.first.arguments, {'path': r'C:\a b\g.zip'});
    reply = (_) => 'baska';
    expect(await shell.exportLogs('x'), LogExportResult.failed);
    reply = (_) => throw PlatformException(code: 'x');
    expect(await shell.exportLogs('x'), LogExportResult.failed);
    expect(await shell.canExportLogs(), isFalse);
    reply = (_) => true;
    expect(await shell.canExportLogs(), isTrue);
    messenger.setMockMethodCallHandler(channel, null); // yerel taraf yok
    expect(await shell.exportLogs('x'), LogExportResult.unavailable);
    expect(await shell.canExportLogs(), isFalse);
  });

  test('yerelden gelen tuş ve deactivated akışlara düşer', () async {
    final keys = <({int code, bool down})>[];
    var deactivated = 0;
    shell.keys.listen(keys.add);
    shell.deactivated.listen((_) => deactivated++);
    await fromNative('key', {'code': 0x11D, 'down': true});
    await fromNative('key', {'code': 0x11D, 'down': false});
    await fromNative('deactivated');
    await Future<void>.delayed(Duration.zero);
    expect(keys, [(code: 0x11D, down: true), (code: 0x11D, down: false)]);
    expect(deactivated, 1);
  });
}
