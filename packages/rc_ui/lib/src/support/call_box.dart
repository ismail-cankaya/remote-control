import 'dart:math' show max;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import 'call_page.dart';
import 'call_video.dart';
import 'support_call.dart';

/// Canlı ekranın üstündeki küçük görüşme kutusu: görüntü, süre, bitirme. Yalnız kendi alanının
/// (ekran görüntüsünün) içinde durur ve sürüklenir; yan panellerin üstüne çıkmaz.
class CallBox extends ConsumerStatefulWidget {
  const CallBox({super.key, required this.onOpen});

  /// Görüşme panelini açar.
  final VoidCallback onOpen;

  @override
  ConsumerState<CallBox> createState() => _CallBoxState();
}

class _CallBoxState extends ConsumerState<CallBox> {
  static const _gap = 8.0;
  var _at = const Offset(_gap, _gap);
  final _box = GlobalKey();

  Offset _inside(Offset o, Size area, Size box) => Offset(
    o.dx.clamp(_gap, max(_gap, area.width - box.width - _gap)),
    o.dy.clamp(_gap, max(_gap, area.height - box.height - _gap)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final call = ref.watch(supportCallProvider);
    if (call == null || !call.live) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, area) => CustomSingleChildLayout(
        delegate: _Place((box) => _inside(_at, area.biggest, box)),
        child: GestureDetector(
          onPanUpdate: (d) => setState(() {
            final size = _box.currentContext?.size ?? Size.zero;
            _at = _inside(_at + d.delta, area.biggest, size);
          }),
          child: Material(
            key: _box,
            color: scheme.surface,
            elevation: 4,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 216,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (area.maxHeight >= 260)
                    CallVideo(call, pcSide: false, height: 120, dense: true),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: widget.onOpen,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                            child: CallStatus(call, compact: true),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.callOpenPanel,
                        icon: const Icon(Icons.tune),
                        onPressed: widget.onOpen,
                      ),
                      IconButton(
                        tooltip: l10n.callEnd,
                        icon: Icon(Icons.call_end, color: scheme.error),
                        onPressed: ref.read(supportCallProvider.notifier).end,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Place extends SingleChildLayoutDelegate {
  _Place(this.place);
  final Offset Function(Size box) place;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();
  @override
  Offset getPositionForChild(Size size, Size childSize) => place(childSize);
  @override
  bool shouldRelayout(_Place old) => true;
}
