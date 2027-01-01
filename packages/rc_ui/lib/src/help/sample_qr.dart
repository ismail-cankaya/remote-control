import 'package:material_ui/material_ui.dart';

/// Örnek QR deseni; okutulamaz. Gerçek kod gibi her temada beyaz üstüne siyahtır.
class SampleQrPainter extends CustomPainter {
  const SampleQrPainter();
  static const _rows = [
    '110101011',
    '100100001',
    '011011010',
    '110010111',
    '001101000',
    '101011101',
    '110100011',
    '100011001',
    '111010110',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final k = (size.width - 8) / 9;
    for (final (j, r) in _rows.indexed) {
      for (var i = 0; i < 9; i++) {
        if (r[i] == '1') {
          canvas.drawRect(
            Rect.fromLTWH(4 + i * k, 4 + j * k, k + .2, k + .2),
            Paint()..color = const Color(0xFF000000),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(SampleQrPainter old) => false;
}
