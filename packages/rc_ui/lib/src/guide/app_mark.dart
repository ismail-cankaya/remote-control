import 'package:material_ui/material_ui.dart';

/// Uygulamanın simgesi (`branding/app-icon.svg` ile aynı çizim ve renkler).
class AppMark extends StatelessWidget {
  const AppMark({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _MarkPainter()),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const navy = Color(0xFF143D73);
    const white = Color(0xFFFFFFFF);
    Paint line(Color color, double w) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.scale(size.width / 512);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 512, 512, const Radius.circular(116)),
      Paint()..color = navy,
    );
    const r = Radius.circular(30);
    canvas.drawPath(
      Path()
        ..moveTo(300, 336)
        ..lineTo(126, 336)
        ..arcToPoint(const Offset(96, 306), radius: r)
        ..lineTo(96, 150)
        ..arcToPoint(const Offset(126, 120), radius: r)
        ..lineTo(358, 120)
        ..arcToPoint(const Offset(388, 150), radius: r)
        ..lineTo(388, 176),
      line(white, 34),
    );
    canvas.drawLine(
      const Offset(176, 396),
      const Offset(286, 396),
      line(white, 34),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(312, 216, 430, 412, r),
      Paint()..color = const Color(0xFF6FA8FF),
    );
    canvas.drawLine(
      const Offset(352, 378),
      const Offset(390, 378),
      line(navy, 16),
    );
    canvas
      ..translate(162, 172)
      ..scale(.56);
    final arrow = Path()
      ..lineTo(190, 70)
      ..lineTo(104, 104)
      ..lineTo(70, 190)
      ..close();
    canvas
      ..drawPath(arrow, Paint()..color = white)
      ..drawPath(arrow, line(white, 28));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}
