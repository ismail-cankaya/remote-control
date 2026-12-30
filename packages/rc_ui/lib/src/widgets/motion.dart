import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Uygulamanın bütün geçiş süreleri. Yaylanma ve büyüyen kart yoktur; sistemde animasyon kapalıysa
/// hiçbiri oynamaz.
const kMotionOpen = Duration(milliseconds: 250);
const kMotionShort = Duration(milliseconds: 200);
const _curve = Curves.easeOutCubic;

/// Açılan sayfanın başladığı yer, genişliğin oranı.
const _shift = .08;

bool motionOff(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Sayfa sağdan hafif kayarak açılır, kapanırken aynı yoldan gider.
class RcPageTransitions extends PageTransitionsBuilder {
  const RcPageTransitions();

  @override
  Duration get transitionDuration => kMotionOpen;
  @override
  Duration get reverseTransitionDuration => kMotionShort;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => motionOff(context)
      ? child
      : _Rise(
          animation: animation,
          from: const Offset(_shift, 0),
          child: child,
        );
}

/// Belirirken [from] kadar öteden yerine kayar.
class _Rise extends StatelessWidget {
  const _Rise({
    required this.animation,
    required this.from,
    this.scale = 1,
    this.fade = true,
    required this.child,
  });
  final Animation<double> animation;
  final Offset from;
  final double scale;
  final bool fade;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (_, child) {
      final v = _curve.transform(animation.value);
      return Opacity(
        opacity: fade ? v : 1,
        child: FractionalTranslation(
          translation: from * (1 - v),
          child: Transform.scale(scale: scale + (1 - scale) * v, child: child),
        ),
      );
    },
    child: child,
  );
}

/// [showDialog] ile aynıdır; pencere telefonda alttan, geniş ekranda ortadan gelir.
Future<T?> showRcDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  animationStyle: motionOff(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: kMotionShort,
          reverseDuration: kMotionShort,
        ),
  builder: (_) => _DialogMotion(child: Builder(builder: builder)),
);

/// Ekran boyutu değişince yalnız kendisi yeniden kurulur; pencerenin içeriği, arkasındaki sayfa
/// kapanmış olsa bile durur.
class _DialogMotion extends StatelessWidget {
  const _DialogMotion({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final still = motionOff(context);
    return _Rise(
      animation: ModalRoute.of(context)!.animation!,
      from: phone && !still ? const Offset(0, .06) : Offset.zero,
      scale: phone || still ? 1 : .97,
      fade: false, // DialogRoute zaten soldurur
      child: child,
    );
  }
}

/// Kabuğun içinde gidilen yer. [tab] aynıyken [depth] artarsa sayfa açılmış, azalırsa geri
/// dönülmüş sayılır; kalanı sekme değişimidir.
@immutable
class MotionPlace {
  const MotionPlace(this.id, {required this.tab, required this.depth});
  final Object id, tab;
  final int depth;
}

enum _Move { fade, open, back }

/// [place] değişince eski görüntünün resmi solar, yeni içerik yerinde belirir. Eski içerik canlı
/// tutulmaz: oturumu, geri tuşu ve yoklamaları hemen kapanır.
class PageMotion extends StatefulWidget {
  const PageMotion({
    super.key,
    required this.place,
    required this.background,
    required this.child,
  });
  final MotionPlace place;
  final Color background;
  final Widget child;

  @override
  State<PageMotion> createState() => _PageMotionState();
}

class _PageMotionState extends State<PageMotion>
    with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final _c = AnimationController(vsync: this, value: 1)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(_drop);
    });
  ui.Image? _old;
  var _move = _Move.fade;

  void _drop() {
    _old?.dispose();
    _old = null;
  }

  @override
  void didUpdateWidget(PageMotion old) {
    super.didUpdateWidget(old);
    final a = old.place, b = widget.place;
    if (a.id == b.id) return;
    _drop();
    if (motionOff(context)) {
      _c.value = 1;
      return;
    }
    _move = a.tab != b.tab || a.depth == b.depth
        ? _Move.fade
        : b.depth > a.depth
        ? _Move.open
        : _Move.back;
    _old = _picture();
    _c.duration = _move == _Move.open ? kMotionOpen : kMotionShort;
    _c.forward(from: 0);
  }

  /// Ekranda duran son kare; alınamazsa yeni içerik yalnız belirir.
  ui.Image? _picture() {
    try {
      final box = _boundary.currentContext?.findRenderObject();
      return (box as RenderRepaintBoundary?)?.toImageSync(
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _drop();
    _c.dispose();
    super.dispose();
  }

  Widget _layer(double opacity, double dx) => Positioned.fill(
    key: const ValueKey('old'),
    child: IgnorePointer(
      child: ExcludeSemantics(
        child: FractionalTranslation(
          translation: Offset(dx, 0),
          child: RawImage(
            image: _old,
            fit: BoxFit.fill,
            opacity: AlwaysStoppedAnimation(opacity),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final v = _curve.transform(_c.value);
        final open = _move == _Move.open;
        // Resim varken yeni içerik altta tam durur: ortak başlık ve şerit titremez.
        final shown = _old == null || open ? v : 1.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (_old != null && open) _layer(1, 0),
            KeyedSubtree(
              key: const ValueKey('new'),
              child: Opacity(
                opacity: shown,
                child: FractionalTranslation(
                  translation: Offset(open ? _shift * (1 - v) : 0, 0),
                  child: child,
                ),
              ),
            ),
            if (_old != null && !open)
              _layer(1 - v, _move == _Move.back ? _shift * v : 0),
          ],
        );
      },
      child: RepaintBoundary(
        key: _boundary,
        child: Material(color: widget.background, child: widget.child),
      ),
    ),
  );
}
