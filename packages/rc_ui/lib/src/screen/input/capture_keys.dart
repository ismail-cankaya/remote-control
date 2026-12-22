import 'input_event.dart';
import 'scan_codes.dart';

/// Yakalanan ham tuşları giriş olaylarına çevirir ve bırakma tuşunu tanır (ADR-0035 §3).
///
/// Ana tuş sağ Ctrl'dir: basılınca bekletilir; başka tuş ya da fare gelirse normal sağ Ctrl
/// olarak gönderilir, tek başına bırakılırsa [onRelease] çağrılır. `Ctrl+Alt+Shift+K` de bırakır.
class CaptureKeys {
  CaptureKeys({required this.send, required this.onRelease});

  final void Function(InputEvent) send;
  final void Function() onRelease;

  static const _host = 'ControlRight';
  final _held = <String>{}; // karşıya basılı gönderilenler
  bool _hostPending = false;

  /// [scan]: [kScanCodes] anahtarı; tanınmayan kod yok sayılır.
  void key(int scan, bool down) {
    final code = kScanCodes[scan];
    if (code == null) return;
    if (down) {
      _down(code);
    } else {
      _up(code);
    }
  }

  void _down(String code) {
    if (code == _host && !_held.contains(_host)) {
      _hostPending = true;
      return;
    }
    beforePointer();
    if (code == 'KeyK' && _any('Control') && _any('Alt') && _any('Shift')) {
      onRelease();
      return;
    }
    _held.add(code);
    send(InputKey(code, true));
  }

  void _up(String code) {
    if (code == _host && _hostPending) {
      _hostPending = false;
      onRelease();
      return;
    }
    if (_held.remove(code)) send(InputKey(code, false));
  }

  bool _any(String mod) =>
      _held.contains('${mod}Left') || _held.contains('${mod}Right');

  /// Fare düğmesi ve tekerlekten önce çağrılır: bekleyen sağ Ctrl gönderilir (Ctrl+tık).
  void beforePointer() {
    if (!_hostPending) return;
    _hostPending = false;
    _held.add(_host);
    send(const InputKey(_host, true));
  }

  /// Yakalama başlarken ve biterken durumu sıfırlar (karşıdaki tuşları `releaseAll` bırakır).
  void reset() {
    _held.clear();
    _hostPending = false;
  }
}
