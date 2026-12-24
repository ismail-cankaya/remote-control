import 'package:rc_desktop/desktop_shell_windows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

void main() {
  test('rc-service durumu', () {
    final s = WindowsDesktopShell.guardSetup(
      '{"installed":"0.7.0","wanted":"0.8.0","running":true,"step":"download","percent":12}',
    );
    expect((s?.installed, s?.percent, s?.outdated), ('0.7.0', 12, true));
    final none = WindowsDesktopShell.guardSetup(
      '{"installed":"","wanted":"0.8.0","running":false,"step":"","percent":0}',
    );
    expect((none?.installed, none?.percent), (null, null));
    expect(WindowsDesktopShell.guardSetup('bozuk'), isNull);
  });

  test('çıkış kodları', () {
    for (final (code, want) in [
      (0, GuardSetupResult.done),
      (-1, GuardSetupResult.cancelled),
      (12, GuardSetupResult.untrusted),
      (15, GuardSetupResult.missing),
      (13, GuardSetupResult.failed),
      (null, GuardSetupResult.failed),
    ]) {
      expect(WindowsDesktopShell.guardSetupResult(code), want);
    }
  });
}
