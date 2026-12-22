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
}
