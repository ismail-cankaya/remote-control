import 'dart:ui';

import 'input_event.dart';
import 'mapper.dart';

/// Dokunmatik kumandadan Android hedefine: tek parmak olduğu gibi sol düğme + konum olarak
/// gider; dokunma, uzun basma ve sürüklemeyi telefondaki ajan süreye göre ayırır
/// (ADR-0030 §7). Uzun basma sağ tıklamaya çevrilmez (ajanda sağ düğme = Geri). İkinci
/// parmak yok sayılır.
class TouchToAndroidMapper extends InputMapper {
  int? _id;

  List<InputEvent> down(int id, Offset pos) {
    if (_id != null) return const [];
    final n = normalize(pos);
    if (n == null) return const [];
    _id = id;
    return [InputMove(n.$1, n.$2), const InputButton(PcButton.left, true)];
  }

  List<InputEvent> move(int id, Offset pos) {
    if (id != _id) return const [];
    final r = videoRect;
    return [
      InputMove(
        ((pos.dx - r.left) / r.width).clamp(0.0, 1.0),
        ((pos.dy - r.top) / r.height).clamp(0.0, 1.0),
      ),
    ];
  }

  List<InputEvent> up(int id) {
    if (id != _id) return const [];
    _id = null;
    return const [InputButton(PcButton.left, false)];
  }
}
