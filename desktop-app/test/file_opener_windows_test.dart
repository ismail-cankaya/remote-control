import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/file_opener_windows.dart';

void main() {
  test('dosya kendi klasöründe; program açılmaz', () async {
    final root = await Directory.systemTemp.createTemp('rc-view');
    addTearDown(() => root.delete(recursive: true));
    final o = WindowsFileOpener(root: root);
    final f = await o.cache.file(
      'tel',
      '/a/ödev.docx',
      'ödev.docx',
      3,
      DateTime(2026),
    );
    expect(f.path, startsWith(root.path));
    expect(f.path, endsWith(r'\ödev.docx'));
    expect(await o.open(File('${root.path}\\kur.exe')), isFalse);
  });

  test('yarım video seyrek dosyadır: sonuna yazınca yer kaplamaz', () async {
    final dir = Directory.systemTemp.createTempSync('rc-seyrek');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}\\video ğ.stream')..writeAsBytesSync([]);
    await makeSparse(f);
    final raf = await f.open(mode: FileMode.append);
    await raf.setPosition(3 << 30);
    await raf.writeByte(1);
    await raf.close();
    expect(f.lengthSync(), (3 << 30) + 1);
    final r = await Process.run('fsutil', ['sparse', 'queryrange', f.path]);
    expect('${r.stdout}', contains('0xc0000000'));
    expect('${r.stdout}', isNot(contains('0x0 ')));
  });
}
