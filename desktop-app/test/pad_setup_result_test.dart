import 'package:flutter_test/flutter_test.dart';
import 'package:rc_desktop/desktop_shell_windows.dart';
import 'package:rc_ui/rc_ui.dart';

/// Kodlar windows-agent/cmd/rc-service/gamepad_driver.go ile aynı olmalı.
void main() {
  test('sürücü kurulumunun çıkış kodları', () {
    for (final (code, want) in [
      (0, PadSetupResult.done),
      (10, PadSetupResult.restart),
      (11, PadSetupResult.offline),
      (12, PadSetupResult.untrusted),
      (13, PadSetupResult.installer),
      (14, PadSetupResult.busy),
      (-1, PadSetupResult.cancelled),
      (-2, PadSetupResult.failed),
      (1, PadSetupResult.failed),
      (null, PadSetupResult.failed),
    ]) {
      expect(WindowsDesktopShell.padSetupResult(code), want, reason: '$code');
    }
  });
}
