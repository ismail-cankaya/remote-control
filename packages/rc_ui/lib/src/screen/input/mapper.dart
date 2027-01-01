import 'dart:math' as math;
import 'dart:ui';

import 'pointer_to_pc.dart';
import 'touch_to_android.dart';
import 'touch_to_pc.dart';

/// Kumandanın giriş türü.
enum ControllerKind { touch, pointer }

/// Yayının hedefi.
enum ScreenTarget { windows, android }

/// Kumanda girişini hedefin giriş olaylarına çevirir.
abstract class InputMapper {
  Rect _video = Rect.zero;
  Size _area = Size.zero;

  /// Görüntü alanı ([area]) ve videonun piksel boyutu ([video]); video alana sığdırılır
  /// (BoxFit.contain), kalan kısım boşluktur. [shown]: büyütülmüş görüntünün yeri, alandan
  /// taşabilir ([ScreenZoom]).
  void setViewport(Size area, Size video, {Rect? shown}) {
    _area = area;
    if (shown != null && !shown.isEmpty) {
      _video = shown;
      return;
    }
    if (video.isEmpty || area.isEmpty) {
      _video = Offset.zero & area;
      return;
    }
    final s = math.min(area.width / video.width, area.height / video.height);
    final w = video.width * s, h = video.height * s;
    _video = Rect.fromLTWH((area.width - w) / 2, (area.height - h) / 2, w, h);
  }

  Size get area => _area;
  Rect get videoRect => _video;

  /// Video içindeyse normalize konum, değilse null.
  (double, double)? normalize(Offset p) {
    if (_video.isEmpty || !_video.contains(p) && !_onEdge(p)) return null;
    return (
      ((p.dx - _video.left) / _video.width).clamp(0.0, 1.0),
      ((p.dy - _video.top) / _video.height).clamp(0.0, 1.0),
    );
  }

  bool _onEdge(Offset p) =>
      p.dx >= _video.left &&
      p.dx <= _video.right &&
      p.dy >= _video.top &&
      p.dy <= _video.bottom;
}

/// Kumanda ve hedef için eşleyici. Fareyle Android'e PC eşleyicisi kullanılır (ajan sağ
/// düğmeyi Geri, tekerleği kaydırma yapar); dokunmayla Android'e [TouchToAndroidMapper].
InputMapper mapperFor(
  ControllerKind c,
  ScreenTarget t, {
  TouchMode touchMode = TouchMode.direct,
}) => switch ((c, t)) {
  (ControllerKind.touch, ScreenTarget.windows) => TouchToPcMapper(
    mode: touchMode,
  ),
  (ControllerKind.pointer, _) => PointerToPcMapper(),
  (ControllerKind.touch, ScreenTarget.android) => TouchToAndroidMapper(),
};
