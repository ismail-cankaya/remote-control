import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../theme/rc_colors.dart';
import 'screen_zoom.dart';

const _frameColor = Color(0xFFFFB02E);

/// Görüntünün altındaki yakınlaştırma düğmeleri.
class ZoomBar extends StatelessWidget {
  const ZoomBar({
    super.key,
    required this.zoom,
    required this.cursor,
    required this.framing,
    required this.onFraming,
    this.onFollow,
  });

  final ScreenZoom zoom;

  /// İmlecin bilinen yeri (0–1).
  final Offset Function() cursor;

  /// Alan seçiliyor mu.
  final bool framing;
  final ValueChanged<bool> onFraming;

  /// null: imleç izlenemez, seçim görünmez.
  final ValueChanged<bool>? onFollow;

  static const step = 1.35;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final wide =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    return Material(
      color: RcColors.of(context).surface,
      child: SizedBox(
        width: double.infinity,
        child: ListenableBuilder(
          listenable: zoom,
          builder: (context, _) {
            final scale = zoom.scale.toStringAsFixed(1);
            final scaleRow = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: l10n.screenZoomOut,
                  icon: const Icon(Icons.remove),
                  onPressed: zoom.scale <= 1
                      ? null
                      : () => zoom.zoomBy(1 / step, cursor: cursor()),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${l10n.localeName == 'tr' ? scale.replaceAll('.', ',') : scale}x',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: l10n.screenZoomIn,
                  icon: const Icon(Icons.add),
                  onPressed: zoom.atMax
                      ? null
                      : () => zoom.zoomBy(step, cursor: cursor()),
                ),
              ],
            );
            final chips = [
              ActionChip(label: Text(l10n.screenZoomFit), onPressed: zoom.fit),
              ActionChip(
                label: Text(l10n.screenZoomFill),
                onPressed: () => zoom.fill(cursor()),
              ),
              if (onFollow case final follow?)
                for (final (on, label) in [
                  (true, l10n.screenZoomFollow),
                  (false, l10n.screenZoomFixed),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: zoom.follow == on,
                    showCheckmark: false,
                    onSelected: (_) => follow(on),
                  ),
              FilterChip(
                label: Text(l10n.screenZoomSelect),
                selected: framing,
                showCheckmark: false,
                onSelected: onFraming,
              ),
            ];
            // Yatayda yer alçak: tek sıra, yana kayar. Dikte hepsi görünür.
            return wide
                ? Center(
                    heightFactor: 1,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(spacing: 6, children: [scaleRow, ...chips]),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Wrap(
                      spacing: 6,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [scaleRow, ...chips],
                    ),
                  );
          },
        ),
      ),
    );
  }
}

/// Büyütülmüş görüntünün neresine bakıldığını gösteren küçük harita; sürüklenince orası görünür.
class ZoomMap extends StatelessWidget {
  const ZoomMap({
    super.key,
    required this.zoom,
    required this.video,
    required this.onMoved,
  });

  final ScreenZoom zoom;
  final Size video;
  final VoidCallback onMoved;

  static const side = 112.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: zoom,
    builder: (context, _) {
      if (!zoom.zoomed || video.isEmpty) return const SizedBox.shrink();
      final size = applyBoxFit(
        BoxFit.contain,
        video,
        const Size.square(side),
      ).destination;
      void go(Offset p) {
        onMoved();
        zoom.centerAt(Offset(p.dx / size.width, p.dy / size.height));
      }

      final v = zoom.visible;
      return Semantics(
        label: RcLocalizations.of(context).screenZoomMap,
        container: true,
        child: GestureDetector(
          key: const Key('zoomMap'),
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => go(d.localPosition),
          onPanUpdate: (d) => go(d.localPosition),
          child: Container(
            width: size.width,
            height: size.height,
            foregroundDecoration: BoxDecoration(
              border: Border.all(color: Colors.white70),
              borderRadius: BorderRadius.circular(6),
            ),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(6),
            ),
            child: CustomPaint(
              painter: _BoxPainter(
                Rect.fromLTRB(
                  v.left * size.width,
                  v.top * size.height,
                  v.right * size.width,
                  v.bottom * size.height,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// İzlenen imleç başka bir ekrandayken görüntünün altında durur.
class CursorAwayNote extends StatelessWidget {
  const CursorAwayNote({super.key, required this.screen, required this.onGo});

  /// Ekranın görünen numarası (1'den başlar).
  final int screen;
  final VoidCallback onGo;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Material(
      color: Colors.black87,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              l10n.screenCursorAway(screen),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Colors.white),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _frameColor),
              onPressed: onGo,
              child: Text(l10n.screenCursorGo),
            ),
          ],
        ),
      ),
    );
  }
}

/// Büyütülecek yerin parmakla çerçevelenmesi: görüntünün üstünü kaplar, bilgisayara dokunma
/// gitmez.
class ZoomFrame extends StatefulWidget {
  const ZoomFrame({super.key, required this.onFrame});
  final ValueChanged<Rect> onFrame;

  @override
  State<ZoomFrame> createState() => _ZoomFrameState();
}

class _ZoomFrameState extends State<ZoomFrame> {
  int? _pointer;
  Offset _from = Offset.zero;
  Rect? _box;

  void _end(PointerEvent e, {bool keep = true}) {
    if (e.pointer != _pointer) return;
    final box = _box;
    setState(() => _pointer = _box = null);
    if (keep && box != null) widget.onFrame(box);
  }

  @override
  Widget build(BuildContext context) => Listener(
    key: const Key('zoomFrame'),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      if (_pointer != null) return;
      _pointer = e.pointer;
      _from = e.localPosition;
    },
    onPointerMove: (e) {
      if (e.pointer != _pointer) return;
      setState(() => _box = Rect.fromPoints(_from, e.localPosition));
    },
    onPointerUp: _end,
    onPointerCancel: (e) => _end(e, keep: false),
    child: CustomPaint(
      painter: _BoxPainter(_box),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            RcLocalizations.of(context).screenZoomSelectHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Colors.white),
          ),
        ),
      ),
    ),
  );
}

class _BoxPainter extends CustomPainter {
  _BoxPainter(this.box);
  final Rect? box;

  @override
  void paint(Canvas canvas, Size size) {
    final b = box?.intersect(Offset.zero & size);
    if (b == null || b.width <= 0 || b.height <= 0) return;
    final inner = b.deflate(math.min(1, math.min(b.width, b.height) / 2));
    canvas
      ..drawRect(inner, Paint()..color = _frameColor.withValues(alpha: .18))
      ..drawRect(
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _frameColor,
      );
  }

  @override
  bool shouldRepaint(_BoxPainter old) => old.box != box;
}
