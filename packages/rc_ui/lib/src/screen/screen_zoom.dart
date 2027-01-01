import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Canlı ekranın bu cihazdaki büyütmesi (7.8.0). Yayın tam boy gelmeyi sürdürür, yalnız
/// çizildiği yer ([rect]) değişir; dokunma aynı dikdörtgenden bilgisayarın noktasına çevrilir.
class ScreenZoom extends ChangeNotifier {
  ScreenZoom({this._follow = true});

  static const maxScale = 6.0;

  /// Bundan küçük büyütme yok sayılır: küçük harita çıkmaz, görüntü ortalanır.
  static const minShown = 1.03;

  /// İzlemeye sığdırılmış görüntüyle geçilince büyütme.
  static const followScale = 2.2;

  /// İmleç, görünen alanın ortasından yarısının bu kadarı uzaklaşınca görüntü kayar.
  static const followMargin = .56;

  /// Çerçevelenen alanın en küçük kenarı (px); altı yanlış dokunmadır.
  static const minFrame = 20.0;

  Size _area = Size.zero;
  Rect _fit = Rect.zero; // büyütülmemiş videonun yeri
  double _scale = 1;
  Offset _center = const Offset(
    .5,
    .5,
  ); // görünen alanın ortası, videoya göre 0–1
  bool _follow;

  double get scale => _scale;
  bool get zoomed => _scale >= minShown;
  bool get atMax => _scale >= _max;

  /// Görüntü imleci izler mi; kapalıysa seçilen alan yerinde durur.
  bool get follow => _follow;
  set follow(bool v) {
    if (v == _follow) return;
    _follow = v;
    notifyListeners();
  }

  /// Videonun alandaki yeri; büyütülünce alandan taşar.
  Rect get rect {
    final w = _fit.width * _scale, h = _fit.height * _scale;
    return Rect.fromLTWH(
      _area.width / 2 - _center.dx * w,
      _area.height / 2 - _center.dy * h,
      w,
      h,
    );
  }

  /// Videonun görünen bölümü (0–1).
  Rect get visible {
    final r = rect;
    if (r.isEmpty) return const Rect.fromLTWH(0, 0, 1, 1);
    return Rect.fromLTRB(
      (-r.left / r.width).clamp(0.0, 1.0),
      (-r.top / r.height).clamp(0.0, 1.0),
      ((_area.width - r.left) / r.width).clamp(0.0, 1.0),
      ((_area.height - r.top) / r.height).clamp(0.0, 1.0),
    );
  }

  /// Çizim dönüşümü: sığdırılmış görüntüyü [rect]'e taşır.
  Matrix4 get transform {
    final r = rect;
    return Matrix4.diagonal3Values(_scale, _scale, 1)..setTranslationRaw(
      r.left - _fit.left * _scale,
      r.top - _fit.top * _scale,
      0,
    );
  }

  /// Alanı boşluksuz dolduran büyütme.
  double get fillScale => _fit.isEmpty
      ? 1
      : math.max(_area.width / _fit.width, _area.height / _fit.height);

  double get _max => math.max(maxScale, fillScale);

  /// Görüntü alanı ya da videonun boyutu. Çizim sırasında çağrılır, dinleyenlere haber vermez.
  void setViewport(Size area, Size video) {
    _area = area;
    if (area.isEmpty || video.isEmpty) {
      _fit = Offset.zero & area;
    } else {
      final f = applyBoxFit(BoxFit.contain, video, area).destination;
      _fit = Alignment.center.inscribe(f, Offset.zero & area);
    }
    _apply(_scale, _center);
  }

  void _apply(double scale, Offset center) {
    _scale = scale.clamp(1.0, _max);
    _center = Offset(
      _axis(center.dx, _area.width, _fit.width * _scale),
      _axis(center.dy, _area.height, _fit.height * _scale),
    );
  }

  /// Videonun dışı görünmesin; video alandan küçükse ortalanır.
  static double _axis(double c, double area, double video) {
    if (video <= area || video <= 0) return .5;
    final half = area / video / 2;
    return c.clamp(half, 1 - half);
  }

  void _set(double scale, Offset center) {
    final before = (_scale, _center);
    _apply(scale, center);
    if (before != (_scale, _center)) notifyListeners();
  }

  /// [from] altındaki nokta [to] altına gelir, görüntü [factor] kat büyür.
  void pinch(double factor, Offset from, Offset to) {
    final r = rect;
    if (r.isEmpty) return;
    final p = Offset(
      (from.dx - r.left) / r.width,
      (from.dy - r.top) / r.height,
    );
    final s = (_scale * factor).clamp(1.0, _max);
    final w = _fit.width * s, h = _fit.height * s;
    _set(
      s,
      p + Offset((_area.width / 2 - to.dx) / w, (_area.height / 2 - to.dy) / h),
    );
  }

  /// Düğmelerle büyütme: ortadaki nokta, izlerken imleç yerinde kalır.
  void zoomBy(double factor, {Offset? cursor}) {
    _set(_scale * factor, _follow && cursor != null ? _near(cursor) : _center);
    if (_follow && cursor != null) this.cursor(cursor);
  }

  Offset _near(Offset c) => visible.contains(c) ? _center : c;

  /// İzlemeye geçilince görüntü büyütülmemişse izlenecek bir şey yoktur: imlecin çevresi büyür.
  void startFollow(Offset cursor) {
    follow = true;
    zoomed ? this.cursor(cursor) : _set(followScale, cursor);
  }

  void fit() => _set(1, const Offset(.5, .5));
  void fill(Offset center) => _set(math.max(1, fillScale), center);

  /// Görüntüyü parmakla sürükleme (px).
  void pan(Offset d) {
    final r = rect;
    if (r.isEmpty) return;
    _set(_scale, _center - Offset(d.dx / r.width, d.dy / r.height));
  }

  /// Küçük haritadan seçilen orta nokta (0–1).
  void centerAt(Offset c) => _set(_scale, c);

  /// Ekranda çerçevelenen alan büyür. false: çerçeve çok küçük ya da görüntünün dışında.
  bool frame(Rect box) {
    final r = rect;
    final b = box.intersect(r);
    if (r.isEmpty || b.width < minFrame || b.height < minFrame) return false;
    final s = math.min(
      _area.width / (b.width / _scale),
      _area.height / (b.height / _scale),
    );
    _set(
      s,
      Offset(
        (b.center.dx - r.left) / r.width,
        (b.center.dy - r.top) / r.height,
      ),
    );
    return true;
  }

  /// İmlecin yeni yeri (0–1): izleme açıksa ve kenara geldiyse görüntü onunla kayar.
  void cursor(Offset p) {
    if (!_follow || !zoomed) return;
    final v = visible;
    final mx = v.width / 2 * followMargin, my = v.height / 2 * followMargin;
    _set(
      _scale,
      Offset(
        _center.dx.clamp(p.dx - mx, p.dx + mx),
        _center.dy.clamp(p.dy - my, p.dy + my),
      ),
    );
  }
}
