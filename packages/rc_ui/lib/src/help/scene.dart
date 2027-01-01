import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../theme/rc_colors.dart';
import 'sample_qr.dart';

/// Rehberin ve Yardım'ın resimleri (ADR-0118): uygulamanın ekranlarını sadeleştirip kendisi çizer.
/// Ekran görüntüsü değildir; temaya ve dile uyar. Bütün ölçüler 360 x 204'lük sahneye göredir.
const kSceneSize = Size(360, 204);

enum HelpDevice { pc, phone }

/// İki cihaz arasındaki işaret.
enum HelpLink { none, dots, toLeft, toRight }

/// Bir adımın resmi: solda ve sağda birer cihaz. [active] dışındaki cihaz soluk çizilir.
@immutable
class HelpScene {
  const HelpScene(
    this.left,
    this.right, {
    this.leftOn = true,
    this.rightOn = true,
    this.link = HelpLink.none,
    this.leftKind = HelpDevice.pc,
    this.rightKind = HelpDevice.phone,
  });

  /// Null: kapalı duran cihaz, yalnız simgesi görünür.
  final HelpScreen? left;
  final HelpScreen? right;
  final bool leftOn;
  final bool rightOn;
  final HelpLink link;
  final HelpDevice leftKind;
  final HelpDevice rightKind;
}

/// Cihazın ekranında görünenler, yukarıdan aşağı.
@immutable
class HelpScreen {
  const HelpScreen(this.items, {this.title, this.centered = false})
    : desk = false,
      filled = false,
      cursor = null;

  /// Masaüstü; [items] verilirse sağ altta bildirim gibi durur.
  const HelpScreen.desk({this.items = const [], this.title, this.cursor})
    : desk = true,
      filled = false,
      centered = false;

  /// Vurgu renginde dolu ekran.
  const HelpScreen.filled(this.items)
    : desk = false,
      filled = true,
      centered = true,
      title = null,
      cursor = null;

  final String? title;
  final List<HelpItem> items;
  final bool desk;
  final bool filled;
  final bool centered;

  /// Masaüstündeki imlecin yeri, ekranın oranı olarak.
  final Offset? cursor;
}

sealed class HelpItem {
  const HelpItem({this.hit = false});

  /// Bu adımda dokunulacak yer.
  final bool hit;
}

/// Liste satırı. [end] sağdaki kısa bilgi, [on] anahtar.
class HRow extends HelpItem {
  const HRow(
    this.text, {
    this.end,
    this.on,
    this.icon,
    this.selected = false,
    super.hit,
  });
  final String text;
  final String? end;
  final bool? on;
  final IconData? icon;
  final bool selected;
}

class HButton extends HelpItem {
  const HButton(this.text, {this.soft = false, super.hit});
  final String text;
  final bool soft;
}

enum HTone { normal, muted, big }

class HText extends HelpItem {
  const HText(this.text, {this.tone = HTone.normal, this.center = false});
  const HText.muted(this.text, {this.center = false}) : tone = HTone.muted;
  const HText.big(this.text, {this.center = true}) : tone = HTone.big;
  final String text;
  final HTone tone;
  final bool center;
}

class HIcon extends HelpItem {
  const HIcon(this.icon, {this.size = 36, super.hit});
  final IconData icon;
  final double size;
}

/// Yazı alanı: üstünde adı, içinde değeri.
class HField extends HelpItem {
  const HField(this.label, this.value, {super.hit});
  final String label;
  final String value;
}

/// Ses ya da süre çubuğu; [value] 0–1.
class HMeter extends HelpItem {
  const HMeter(this.value, {super.hit});
  final double value;
}

class HQr extends HelpItem {
  const HQr({this.size = 62});
  final double size;
}

/// Yan yana kutular; [hitAt] dokunulacak olan.
class HTiles extends HelpItem {
  const HTiles(this.tiles, {this.hitAt, this.columns = 2});
  final List<(IconData, String)> tiles;
  final int? hitAt;
  final int columns;
}

/// Öğeleri yan yana koyar.
class HPair extends HelpItem {
  const HPair(this.a, this.b);
  final HelpItem a;
  final HelpItem b;
}

/// Telefonda görünen bilgisayar ekranı. [touch] dokunulan yer, [frame] seçilen alan (oran).
class HDesk extends HelpItem {
  const HDesk({this.touch, this.frame, this.zoom = 1, super.hit});
  final Offset? touch;
  final Rect? frame;
  final double zoom;
}

/// Kalan boşluğu doldurur; sonrakiler alta iner.
class HFill extends HelpItem {
  const HFill();
}

/// [scene]'i bulunduğu genişliğe sığdırır. Ekran okuyucu [label]'ı okur; verilmezse sahneden çıkarılır.
class HelpArt extends StatelessWidget {
  const HelpArt(this.scene, {super.key, this.label});
  final HelpScene scene;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Semantics(
      image: true,
      label: label ?? describeScene(RcLocalizations.of(context), scene),
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: c.selected,
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: AspectRatio(
            aspectRatio: kSceneSize.width / kSceneSize.height,
            child: FittedBox(
              child: MediaQuery.withNoTextScaling(
                child: SizedBox.fromSize(
                  size: kSceneSize,
                  child: _Stage(scene),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Telefonda Cihazlar, Ekran" gibi kısa anlatım: parlak cihazlar, başlıkları ve dokunulacak yer.
String describeScene(RcLocalizations l, HelpScene s) {
  String? hitOf(List<HelpItem> items) {
    for (final i in items) {
      final t = switch (i) {
        HRow(hit: true, :final text) => text,
        HButton(hit: true, :final text) => text,
        HField(hit: true, :final label) => label,
        HTiles(:final tiles, :final hitAt?) => tiles[hitAt].$2,
        HPair(:final a, :final b) => hitOf([a, b]),
        _ => null,
      };
      if (t != null) return t;
    }
    return null;
  }

  return [
    for (final (on, screen, kind) in [
      (s.leftOn, s.left, s.leftKind),
      (s.rightOn, s.right, s.rightKind),
    ])
      if (on)
        [
          kind == HelpDevice.pc ? l.helpOnPc : l.helpOnPhone,
          ?screen?.title,
          ?hitOf(screen?.items ?? const []),
        ].join(', '),
  ].join('. ');
}

class _Stage extends StatelessWidget {
  const _Stage(this.s);
  final HelpScene s;

  /// Cihazların yeri: kasa dikdörtgenleri.
  static (Rect, Rect) _place(HelpDevice a, HelpDevice b) => switch ((a, b)) {
    (HelpDevice.pc, HelpDevice.phone) => const (
      Rect.fromLTWH(6, 14, 212, 146),
      Rect.fromLTWH(236, 3, 120, 198),
    ),
    (HelpDevice.phone, HelpDevice.pc) => const (
      Rect.fromLTWH(4, 3, 120, 198),
      Rect.fromLTWH(142, 14, 212, 146),
    ),
    (HelpDevice.pc, HelpDevice.pc) => const (
      Rect.fromLTWH(2, 20, 168, 140),
      Rect.fromLTWH(190, 20, 168, 140),
    ),
    (HelpDevice.phone, HelpDevice.phone) => const (
      Rect.fromLTWH(46, 3, 120, 198),
      Rect.fromLTWH(194, 3, 120, 198),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final (a, b) = _place(s.leftKind, s.rightKind);
    final mid = Offset((a.right + b.left) / 2, 88);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _device(a, s.leftKind, s.left, s.leftOn),
        _device(b, s.rightKind, s.right, s.rightOn),
        if (s.link == HelpLink.dots)
          Positioned(
            left: mid.dx - 9,
            top: mid.dy - 2,
            child: Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      color: c.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        if (s.link == HelpLink.toLeft || s.link == HelpLink.toRight)
          Positioned(
            left: mid.dx - 15,
            top: mid.dy - 15,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: c.surface,
                shape: BoxShape.circle,
                border: Border.all(color: c.line, width: 1.5),
              ),
              child: Icon(
                s.link == HelpLink.toLeft
                    ? Icons.arrow_back
                    : Icons.arrow_forward,
                size: 19,
                color: c.accent,
              ),
            ),
          ),
      ],
    );
  }

  Widget _device(Rect r, HelpDevice kind, HelpScreen? screen, bool on) =>
      Positioned.fromRect(
        rect: r,
        child: Opacity(
          opacity: on ? 1 : .38,
          child: _Body(kind: kind, screen: screen),
        ),
      );
}

class _Body extends StatelessWidget {
  const _Body({required this.kind, required this.screen});
  final HelpDevice kind;
  final HelpScreen? screen;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final pc = kind == HelpDevice.pc;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (pc) ...[
          Positioned(
            left: 0,
            right: 0,
            bottom: -12,
            child: Center(
              child: Container(width: 8, height: 14, color: c.muted),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: -15,
            child: Center(
              child: Container(
                width: 60,
                height: 5,
                decoration: BoxDecoration(
                  color: c.muted,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
        Positioned.fill(
          child: Container(
            padding: EdgeInsets.all(pc ? 6 : 5),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.muted, width: 1.2),
              borderRadius: BorderRadius.circular(pc ? 10 : 18),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(pc ? 5 : 13),
              child: _Screen(kind: kind, screen: screen),
            ),
          ),
        ),
      ],
    );
  }
}

class _Screen extends StatelessWidget {
  const _Screen({required this.kind, required this.screen});
  final HelpDevice kind;
  final HelpScreen? screen;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final s = screen;
    if (s == null) {
      return ColoredBox(
        color: c.ground,
        child: Center(
          child: Icon(
            kind == HelpDevice.pc ? Icons.computer : Icons.smartphone,
            size: 46,
            color: c.muted,
          ),
        ),
      );
    }
    if (s.desk) {
      return Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _DeskPainter(c, cursor: s.cursor)),
          if (s.items.isNotEmpty)
            Positioned(
              right: 5,
              bottom: 17,
              width: kind == HelpDevice.pc ? 124 : 96,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.line),
                ),
                child: _Items(s, kind),
              ),
            ),
        ],
      );
    }
    return ColoredBox(
      color: s.filled ? c.accent : c.ground,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, kind == HelpDevice.pc ? 7 : 10, 8, 7),
        child: _Items(s, kind),
      ),
    );
  }
}

class _Items extends StatelessWidget {
  const _Items(this.s, this.kind);
  final HelpScreen s;
  final HelpDevice kind;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Column(
      mainAxisSize: s.desk ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: s.centered
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.title case final t?)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text(
              t,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: s.centered ? TextAlign.center : null,
              style: _style(c.ink, kind == HelpDevice.pc ? 12.5 : 11.5, 700),
            ),
          ),
        for (final (i, item) in s.items.indexed)
          if (item is HFill)
            const Spacer()
          else
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 5),
              child: _item(c, item),
            ),
      ],
    );
  }

  static TextStyle _style(Color color, double size, [int weight = 600]) =>
      TextStyle(
        color: color,
        fontSize: size,
        height: 1.2,
        letterSpacing: 0,
        fontWeight: FontWeight.values[weight ~/ 100 - 1],
      );

  Widget _item(RcColors c, HelpItem item) {
    final ink = s.filled ? c.onAccent : c.ink;
    final child = switch (item) {
      HRow() => _row(c, item),
      HButton() => _button(c, item),
      HText() => Text(
        item.text,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        textAlign: item.center || s.centered ? TextAlign.center : null,
        style: switch (item.tone) {
          HTone.normal => _style(ink, 10.5),
          HTone.muted => _style(s.filled ? c.onAccent : c.muted, 10, 500),
          HTone.big => _style(s.filled ? c.onAccent : c.onSelected, 19, 800),
        },
      ),
      HIcon() => Center(
        child: Icon(
          item.icon,
          size: item.size,
          color: s.filled ? c.onAccent : c.accent,
        ),
      ),
      HField() => _field(c, item),
      HMeter() => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Container(
          height: 8,
          color: c.raised,
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: item.value,
            child: ColoredBox(color: c.accent, child: const SizedBox.expand()),
          ),
        ),
      ),
      HQr() => Center(
        child: CustomPaint(
          size: Size.square(item.size),
          painter: const SampleQrPainter(),
        ),
      ),
      HTiles() => _tiles(c, item),
      HPair() => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _item(c, item.a)),
          const SizedBox(width: 5),
          Expanded(child: _item(c, item.b)),
        ],
      ),
      HDesk() => AspectRatio(
        aspectRatio: 190 / 128,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: CustomPaint(
            painter: _DeskPainter(
              c,
              cursor: item.touch,
              frame: item.frame,
              zoom: item.zoom,
            ),
          ),
        ),
      ),
      HFill() => const SizedBox(),
    };
    return item.hit ? HelpHit(child: child) : child;
  }

  Widget _row(RcColors c, HRow r) => Container(
    constraints: const BoxConstraints(minHeight: 21),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
    decoration: BoxDecoration(
      color: r.selected ? c.selected : c.raised,
      borderRadius: BorderRadius.circular(6),
      border: r.selected ? Border.all(color: c.accent) : null,
    ),
    child: Row(
      children: [
        if (r.icon case final i?) ...[
          Icon(i, size: 12, color: r.selected ? c.onSelected : c.muted),
          const SizedBox(width: 5),
        ],
        Expanded(
          child: _Words(
            r.text,
            maxLines: 5,
            style: _style(r.selected ? c.onSelected : c.ink, 10.5),
          ),
        ),
        if (r.end case final e?) ...[
          const SizedBox(width: 4),
          Text(e, style: _style(c.onSelected, 10, 700)),
        ],
        if (r.on case final on?) ...[
          const SizedBox(width: 4),
          Container(
            width: 20,
            height: 12,
            padding: const EdgeInsets.all(2),
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
              color: on ? c.accent : c.muted,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: on ? c.onAccent : c.surface,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _button(RcColors c, HButton b) => Container(
    constraints: const BoxConstraints(minHeight: 21),
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3.5),
    decoration: BoxDecoration(
      color: b.soft ? c.raised : c.accent,
      borderRadius: BorderRadius.circular(7),
    ),
    child: _Words(
      b.text,
      maxLines: 3,
      textAlign: TextAlign.center,
      style: _style(b.soft ? c.ink : c.onAccent, 10.5, 700),
    ),
  );

  Widget _field(RcColors c, HField f) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: c.muted),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _style(c.muted, 9, 500),
        ),
        Text(
          f.value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _style(c.ink, 10.5),
        ),
      ],
    ),
  );

  Widget _tiles(RcColors c, HTiles t) => Column(
    children: [
      for (var i = 0; i < t.tiles.length; i += t.columns)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 5),
          child: Row(
            children: [
              for (var j = i; j < i + t.columns; j++) ...[
                if (j > i) const SizedBox(width: 5),
                Expanded(
                  child: j >= t.tiles.length
                      ? const SizedBox()
                      : _tile(c, t.tiles[j], j == t.hitAt),
                ),
              ],
            ],
          ),
        ),
    ],
  );

  Widget _tile(RcColors c, (IconData, String) t, bool hit) {
    final box = Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: hit ? c.selected : c.raised,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(t.$1, size: 14, color: hit ? c.onSelected : c.ink),
          const SizedBox(height: 1),
          Text(
            t.$2,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _style(hit ? c.onSelected : c.ink, 9),
          ),
        ],
      ),
    );
    return hit ? HelpHit(child: box) : box;
  }
}

/// Dokunulacak yerin çerçevesi. Görününce üç kez büyür ve durur; sistemde animasyon kapalıysa oynamaz.
class HelpHit extends StatefulWidget {
  const HelpHit({super.key, required this.child});
  final Widget child;

  @override
  State<HelpHit> createState() => _HelpHitState();
}

class _HelpHitState extends State<HelpHit> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (_c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _HitPainter(_c, RcColors.of(context).danger),
    child: widget.child,
  );
}

class _HitPainter extends CustomPainter {
  _HitPainter(this.a, this.color) : super(repaint: a);
  final Animation<double> a;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = a.value * 3 % 1;
    final grow = 2.0 + 3 * (1 - (2 * t - 1).abs());
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).inflate(grow),
        const Radius.circular(9),
      ),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HitPainter old) => old.color != color || old.a != a;
}

/// İki pencereli sade bir masaüstü.
class _DeskPainter extends CustomPainter {
  _DeskPainter(this.c, {this.cursor, this.frame, this.zoom = 1});
  final RcColors c;
  final Offset? cursor;
  final Rect? frame;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    void box(double x, double y, double w, double h, Color color, double r) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          Paint()..color = color,
        );
    void window(double x, double y, double w, double h) {
      box(x - .7, y - .7, w + 1.4, h + 1.4, c.line, 4);
      box(x, y, w, h, c.surface, 4);
      box(x, y, w, 9, c.raised, 3);
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 190, size.height / 128);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 190, 128),
      Paint()..color = c.selected,
    );
    canvas.save();
    if (zoom != 1) {
      final at = cursor ?? const Offset(.5, .5);
      canvas.translate(95 - at.dx * 190 * zoom, 64 - at.dy * 128 * zoom);
      canvas.scale(zoom);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 190, 128),
        Paint()..color = c.selected,
      );
    }
    window(18, 14, 96, 66);
    for (final (y, w) in const [(32.0, 60.0), (42.0, 74.0), (52.0, 48.0)]) {
      box(26, y, w, 5, c.line, 2);
    }
    window(92, 42, 80, 58);
    for (final (y, w) in const [(60.0, 50.0), (70.0, 36.0)]) {
      box(100, y, w, 5, c.line, 2);
    }
    canvas.drawRect(
      const Rect.fromLTWH(0, 114, 190, 14),
      Paint()..color = c.surface,
    );
    box(84, 117, 8, 8, c.accent, 2);
    box(97, 117, 8, 8, c.raised, 2);
    if (cursor case final p?) {
      final k = 1 / (zoom == 1 ? 1 : zoom * .7);
      canvas
        ..save()
        ..translate(p.dx * 190, p.dy * 128)
        ..scale(k)
        ..drawPath(
          Path()
            ..lineTo(15, 6)
            ..lineTo(8, 9)
            ..lineTo(5, 16)
            ..close(),
          Paint()..color = c.ink,
        )
        ..restore();
    }
    canvas.restore();
    if (frame case final f?) {
      canvas.drawRect(
        Rect.fromLTWH(f.left * 190, f.top * 128, f.width * 190, f.height * 128),
        Paint()
          ..color = c.danger
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DeskPainter old) =>
      old.c != c ||
      old.cursor != cursor ||
      old.frame != frame ||
      old.zoom != zoom;
}

/// En uzun sözcüğü satıra sığmayan yazıyı biraz küçültür, sözcük ortadan bölünmesin.
class _Words extends StatelessWidget {
  const _Words(
    this.text, {
    required this.maxLines,
    required this.style,
    this.textAlign,
  });
  final String text;
  final int maxLines;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textDirection: Directionality.of(context),
      )..layout();
      final word = painter.minIntrinsicWidth + 0.5;
      painter.dispose();
      final size = word <= box.maxWidth
          ? style.fontSize!
          : (style.fontSize! * box.maxWidth / word).clamp(7.5, style.fontSize!);
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: style.copyWith(fontSize: size),
      );
    },
  );
}
