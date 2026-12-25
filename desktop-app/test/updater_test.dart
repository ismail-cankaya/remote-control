import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/updater_windows.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  test('rc-service çıktısı', () {
    final n = WindowsUpdater.updateInfo(
      '{"current":"6.0.0","latest":"6.1.0","notes":{"tr":"Yenilik"},"running":false,"step":"","percent":0}',
      checked: true,
    )!;
    expect((n.latest, n.notes['tr'], n.reason), ('6.1.0', 'Yenilik', null));
    final none = WindowsUpdater.updateInfo(
      '{"current":"6.0.0","running":false,"step":"","percent":0,"reason":"missing"}',
      checked: true,
    )!;
    expect((none.latest, none.reason), (null, UpdateResult.missing));
    final down = WindowsUpdater.updateInfo(
      '{"current":"6.0.0","running":true,"step":"download","percent":40,"target":"6.1.0"}',
    )!;
    expect((down.percent, down.failedTarget), (40, null));
    final bad = WindowsUpdater.updateInfo(
      '{"current":"6.0.0","running":false,"step":"failed","percent":0,"reason":"installer","target":"6.1.0"}',
    )!;
    expect((bad.failedTarget, bad.reason), ('6.1.0', null));
    expect(WindowsUpdater.updateInfo('bozuk'), isNull);
  });

  test('çıkış kodları', () {
    for (final (code, want) in [
      (0, UpdateResult.started),
      (-1, UpdateResult.cancelled),
      (11, UpdateResult.offline),
      (12, UpdateResult.untrusted),
      (15, UpdateResult.missing),
      (16, UpdateResult.unsupported),
      (13, UpdateResult.failed),
      (null, UpdateResult.failed),
    ]) {
      expect(WindowsUpdater.updateResult(code), want);
    }
  });
}
