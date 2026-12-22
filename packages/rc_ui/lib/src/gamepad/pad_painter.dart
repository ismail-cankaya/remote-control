import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../theme/rc_colors.dart';
import 'pad_input.dart';
import 'pad_layout.dart';
import 'pad_text.dart';

/// Kol yüzeyini çizer. Oyunda [input] değiştikçe yalnız bu katman yeniden çizilir;
/// düzenleyicide [input] yoktur ve [selected] çerçevelenir.
class PadPainter extends CustomPainter {
  PadPainter({
    required this.layout,
    required this.colors,
    required this.l10n,
    this.input,
    this.selected,
    this.showHidden,
    super.repaint,
  });

  final PadLayout layout;
  final RcColors colors;
  final RcLocalizations l10n;
  final PadInput? input;
  final PadControl? selected;

  /// Düzenleyicide seçili gizli parça soluk çizilir.
  final PadControl? showHidden;

  @override
  void paint(Canvas canvas, Size size) {
    if (layout.opacity < 1) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Color.fromRGBO(0, 0, 0, layout.opacity),
      );
    }
    for (final MapEntry(:key, :value) in layout.rects(size).entries) {
      _control(canvas, key, value);
    }
    if (layout.opacity < 1) canvas.restore();
    if (showHidden case final c? when layout.places[c]!.hidden) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = const Color.fromRGBO(0, 0, 0, 0.4),
      );
      _control(canvas, c, PadLayout.rectOf(layout.places[c]!, size));
      canvas.restore();
    }
    if (selected case final c?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          PadLayout.rectOf(layout.places[c]!, size).inflate(5),
          const Radius.circular(12),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = colors.accent,
      );
    }
  }

  void _control(Canvas canvas, PadControl c, Rect r) {
    final on = input?.pressed(c) ?? false;
    final v = input?.value(c) ?? Offset.zero;
    switch (c.kind) {
      case PadKind.button:
        final shape = PadLayout.isRound(r)
            ? RRect.fromRectAndRadius(r, Radius.circular(r.width / 2))
            : RRect.fromRectAndRadius(r, const Radius.circular(14));
        _box(canvas, shape, on);
        if (c == PadControl.guide) {
          _icon(canvas, Icons.sports_esports, r.center, r.width * 0.5, on);
        } else {
          _text(canvas, padControlLabel(l10n, c), r, on);
        }
      case PadKind.stick:
        final radius = r.width / 2;
        _box(
          canvas,
          RRect.fromRectAndRadius(r, Radius.circular(radius)),
          false,
        );
        final k = Rect.fromCircle(
          center: r.center + Offset(v.dx, -v.dy) * radius * 0.55,
          radius: radius * 0.45,
        );
        _box(
          canvas,
          RRect.fromRectAndRadius(k, Radius.circular(radius)),
          on,
          knob: true,
        );
        _text(canvas, padControlLabel(l10n, c), k, on, knob: true);
      case PadKind.dpad:
        final arm = r.width * 0.36;
        final path = Path.combine(
          PathOperation.union,
          Path()..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: r.center, width: arm, height: r.height),
              const Radius.circular(10),
            ),
          ),
          Path()..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: r.center, width: r.width, height: arm),
              const Radius.circular(10),
            ),
          ),
        );
        canvas
          ..drawPath(path, Paint()..color = colors.raised)
          ..drawPath(path, _stroke(false));
        for (final (d, icon) in const [
          (Offset(0, 1), Icons.keyboard_arrow_up),
          (Offset(0, -1), Icons.keyboard_arrow_down),
          (Offset(-1, 0), Icons.keyboard_arrow_left),
          (Offset(1, 0), Icons.keyboard_arrow_right),
        ]) {
          final hit =
              (d.dx != 0 && d.dx == v.dx) || (d.dy != 0 && d.dy == v.dy);
          final at = r.center + Offset(d.dx, -d.dy) * (r.width - arm) / 2;
          if (hit) {
            canvas.drawCircle(at, arm * 0.48, Paint()..color = colors.accent);
          }
          _icon(canvas, icon, at, arm * 0.8, hit);
        }
      case PadKind.pedal:
        final shape = RRect.fromRectAndRadius(r, const Radius.circular(18));
        _box(canvas, shape, false);
        canvas
          ..save()
          ..clipRRect(shape)
          ..drawRect(
            Rect.fromLTRB(
              r.left,
              r.bottom - r.height * v.dy,
              r.right,
              r.bottom,
            ),
            Paint()..color = colors.accent,
          )
          ..restore()
          ..drawRRect(shape, _stroke(on));
        _text(canvas, padControlLabel(l10n, c), r, v.dy > 0.5);
    }
  }

  Paint _stroke(bool on) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = on ? 4 : 1.5
    ..color = on ? colors.ink : colors.muted;

  void _box(Canvas canvas, RRect shape, bool on, {bool knob = false}) {
    canvas
      ..drawRRect(
        shape,
        Paint()
          ..color = on
              ? colors.accent
              : knob
              ? colors.selected
              : colors.raised,
      )
      ..drawRRect(shape, _stroke(on));
  }

  Color _ink(bool on, bool knob) => on
      ? colors.onAccent
      : knob
      ? colors.onSelected
      : colors.ink;

  /// Yazı düğmeye sığacak boydadır; sistem yazı boyutu düğme boyutuyla (düzenleyici) karşılanır.
  void _text(Canvas canvas, String s, Rect r, bool on, {bool knob = false}) {
    if (s.isEmpty) return;
    final base = min(r.width, r.height) * (s.length > 2 ? 0.34 : 0.4);
    var tp = _layout(s, base, _ink(on, knob));
    final room = r.width * 0.84;
    if (tp.width > room) {
      final smaller = _layout(s, base * room / tp.width, _ink(on, knob));
      tp.dispose();
      tp = smaller;
    }
    tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  TextPainter _layout(String s, double size, Color color) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: 'packages/rc_ui/Manrope',
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _icon(Canvas canvas, IconData i, Offset at, double size, bool on) {
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(i.codePoint),
        style: TextStyle(
          fontFamily: i.fontFamily,
          package: i.fontPackage,
          fontSize: size,
          color: _ink(on, false),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final MapEntry(:key, :value) in layout.rects(size).entries)
          CustomPainterSemantics(
            key: ValueKey(key),
            rect: value,
            properties: SemanticsProperties(
              label: padControlName(l10n, key),
              button: true,
              textDirection: TextDirection.ltr,
            ),
          ),
      ];

  @override
  bool shouldRepaint(PadPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.colors != colors ||
      oldDelegate.input != input ||
      oldDelegate.selected != selected ||
      oldDelegate.showHidden != showHidden;

  @override
  bool shouldRebuildSemantics(PadPainter oldDelegate) =>
      oldDelegate.layout != layout;
}
