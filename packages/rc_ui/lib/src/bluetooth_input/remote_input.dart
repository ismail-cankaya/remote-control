import 'dart:async';

import '../screen/input/input_event.dart';
import 'bt_touchpad.dart';
import 'key_layouts.dart';

/// Fare ve klavyenin bilgisayara giden yolu: Bluetooth (`BtSender`) ya da Wi-Fi
/// ([NetInputSender]).
abstract class RemoteInput implements BtMouse {
  /// Özel tuş ya da değiştirici (W3C kodu).
  void key(String code, bool down);

  /// Metni yazar; yazılamayan karakterleri atlar ve döndürür.
  Set<String> type(BtKeyLayout layout, String text);

  /// Metin bilgisayarın klavye düzenine bağlı mı.
  bool get usesLayout;

  void releaseAll();
}

/// Olayları ajanın `input.send` metoduyla gönderir (ADR-0056). Aynı anda tek istek açıktır;
/// o sırada biriken fare hareketleri birleşir. Metin hiçbir yere yazılmaz.
class NetInputSender implements RemoteInput {
  NetInputSender(this._send, {required this.onResult});

  static const maxEvents = 64;
  static const maxText = 64;
  static const keepHeld = Duration(seconds: 1);

  final Future<void> Function(List<Map<String, Object?>> events) _send;

  /// Son gönderimin hatası; başarılıysa null.
  final void Function(Object? error) onResult;

  final _queue = <InputEvent>[];
  final _held = <String>{};
  Timer? _keep;
  bool _busy = false;
  bool _closed = false;

  @override
  bool get usesLayout => false;

  @override
  void move(int dx, int dy) {
    if (_queue.lastOrNull case InputMoveBy(dx: final x, dy: final y)) {
      _queue.last = InputMoveBy(x + dx, y + dy);
    } else {
      _add(InputMoveBy(dx, dy));
    }
  }

  @override
  void wheel(int wheel, int pan) => _add(InputWheel(pan * 120, wheel * 120));

  @override
  void button(PcButton b, bool down) {
    if (_hold(b.name, down)) _add(InputButton(b, down));
  }

  @override
  void key(String code, bool down) {
    if (_hold(code, down)) _add(InputKey(code, down));
  }

  bool _hold(String id, bool down) => down ? _held.add(id) : _held.remove(id);

  @override
  Set<String> type(BtKeyLayout layout, String text) {
    final run = StringBuffer();
    var n = 0;
    void flush() {
      if (n > 0) _add(InputText('$run'));
      run.clear();
      n = 0;
    }

    for (final r in text.replaceAll('\r\n', '\n').runes) {
      final special = switch (r) {
        0x0A => 'Enter',
        0x09 => 'Tab',
        _ => null,
      };
      if (special != null) {
        flush();
        this
          ..key(special, true)
          ..key(special, false);
        continue;
      }
      run.writeCharCode(r);
      if (++n == maxText) flush();
    }
    flush();
    return const {};
  }

  @override
  void releaseAll() {
    _queue.clear();
    _held.clear();
    _add(const InputReleaseAll());
  }

  /// Basılı kalanları bırakır; sonrası gönderilmez.
  void close() {
    if (_closed) return;
    releaseAll();
    _closed = true;
    _keep?.cancel();
  }

  void _add(InputEvent e) {
    if (_closed) return;
    _queue.add(e);
    if (!_busy) unawaited(_pump());
  }

  Future<void> _pump() async {
    _busy = true;
    // Aynı anda gelen olaylar (tık = bas + bırak) tek istekte gitsin.
    await null;
    try {
      do {
        final n = _queue.length.clamp(0, maxEvents);
        final events = [for (final e in _queue.take(n)) e.toJson()];
        _queue.removeRange(0, n);
        await _send(events);
        if (!_closed) onResult(null);
      } while (_queue.isNotEmpty);
    } catch (e) {
      _queue.clear();
      _held.clear();
      if (!_closed) onResult(e);
    } finally {
      _busy = false;
      _keepAlive();
    }
  }

  /// Basılı tuş varken ajan haber bekler; gelmezse bırakır.
  void _keepAlive() {
    _keep?.cancel();
    _keep = _held.isEmpty || _closed
        ? null
        : Timer(keepHeld, () {
            if (!_busy) unawaited(_pump());
          });
  }
}
