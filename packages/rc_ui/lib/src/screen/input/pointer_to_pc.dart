import 'dart:ui';

import 'input_event.dart';
import 'mapper.dart';

/// Fare/dokunmatik yüzey (PC kumandası) olaylarını doğrudan çevirir.
class PointerToPcMapper extends InputMapper {
  double _wx = 0, _wy = 0; // çentik altı kaydırma birikimi

  /// Video dışındaki konum gönderilmez.
  List<InputEvent> move(Offset pos) {
    final n = normalize(pos);
    return n == null ? const [] : [InputMove(n.$1, n.$2)];
  }

  List<InputEvent> button(PcButton b, bool down) => [InputButton(b, down)];

  /// Flutter kaydırma deltası (piksel; pozitif dy aşağı). 100 px = bir çentik (120).
  List<InputEvent> scroll(Offset delta) {
    _wx += delta.dx * 1.2;
    _wy += -delta.dy * 1.2;
    final dx = _wx.truncate(), dy = _wy.truncate();
    if (dx == 0 && dy == 0) return const [];
    _wx -= dx;
    _wy -= dy;
    return [InputWheel(dx, dy)];
  }
}
