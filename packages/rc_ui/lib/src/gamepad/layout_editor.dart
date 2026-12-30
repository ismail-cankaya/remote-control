import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../screens/panel/panel_common.dart' show confirmDialog;
import '../screens/settings/look_settings.dart';
import '../theme/rc_colors.dart';
import '../widgets/motion.dart';
import '../widgets/settings_group.dart';
import 'landscape_scope.dart';
import 'pad_layout.dart';
import 'pad_painter.dart';
import 'pad_text.dart';

/// Düzenleyicinin durumu: her adım geri alınabilir.
class PadEditor extends ChangeNotifier {
  PadEditor(this._saved) : _layout = _saved;

  static const nudge = 0.02, sizeStep = 0.1;

  PadLayout _saved;
  PadLayout _layout;
  final _undo = <PadLayout>[];
  PadControl _selected = PadControl.a;

  PadLayout get layout => _layout;
  PadControl get selected => _selected;
  PadPlace get place => _layout.places[_selected]!;
  bool get canUndo => _undo.isNotEmpty;
  bool get dirty => _layout != _saved;

  void select(PadControl c) {
    if (c == _selected) return;
    _selected = c;
    notifyListeners();
  }

  void apply(PadLayout next) {
    if (next == _layout) return;
    _undo.add(_layout);
    _layout = next;
    notifyListeners();
  }

  /// Parçayı [by] kadar taşır; [area] dışına çıkmaz. [step] false ise geri alma adımı
  /// eklenmez (sürükleme sürüyor).
  void moveBy(Offset by, Size area, {bool step = true}) {
    final half = PadLayout.rectOf(place, area).size / 2;
    double axis(double at, double d, double full, double h) =>
        (at * full + d).clamp(h, full - h).toDouble() / full;
    // Kayıtlı yer ekran dışına taşıyorsa görünen yerinden başlar.
    final from = place.copyWith(
      x: axis(place.x, 0, area.width, half.width),
      y: axis(place.y, 0, area.height, half.height),
    );
    final next = _layout.place(
      _selected,
      from.copyWith(
        x: axis(from.x, by.dx, area.width, half.width),
        y: axis(from.y, by.dy, area.height, half.height),
      ),
    );
    if (step) return apply(next);
    _layout = next;
    notifyListeners();
  }

  /// Sürükleme başladı: bütün hareket tek adımdır.
  void beginDrag() => _undo.add(_layout);

  void endDrag() {
    if (_undo.isNotEmpty && _undo.last == _layout) _undo.removeLast();
    notifyListeners();
  }

  void resize(double by) =>
      apply(_layout.place(_selected, place.copyWith(scale: place.scale + by)));

  void toggleHidden() =>
      apply(_layout.place(_selected, place.copyWith(hidden: !place.hidden)));

  void undo() {
    if (_undo.isEmpty) return;
    _layout = _undo.removeLast();
    notifyListeners();
  }

  void saved(PadLayout l) {
    _saved = l;
    notifyListeners();
  }
}

/// Kullanıcının düzenini değiştirir (ADR-0040 §3). Parçalar sürüklenerek ya da düğmelerle
/// taşınır; hazır profiller düzenlenmez, kopyaları düzenlenir.
class LayoutEditorScreen extends ConsumerStatefulWidget {
  const LayoutEditorScreen({super.key, required this.layout});
  final PadLayout layout;

  @override
  ConsumerState<LayoutEditorScreen> createState() => _LayoutEditorScreenState();
}

class _LayoutEditorScreenState extends ConsumerState<LayoutEditorScreen> {
  late final _e = PadEditor(widget.layout);

  /// Parçayı sürükleyen parmak.
  int? _drag;

  @override
  void dispose() {
    _e.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l = _e.layout;
    final ok = await savePref(
      context,
      ref,
      (p) => p.copyWith(
        padLayouts: [for (final x in p.padLayouts) x.id == l.id ? l : x],
      ),
    );
    if (!ok || !mounted) return;
    _e.saved(l);
    messenger.showSnackBar(SnackBar(content: Text(l10n.padSaved)));
  }

  Future<void> _leave() async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.padDiscardTitle,
      body: l10n.padDiscardBody,
      confirmLabel: l10n.padDiscard,
    );
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    return LandscapeScope(
      child: ListenableBuilder(
        listenable: _e,
        builder: (context, _) => PopScope(
          canPop: !_e.dirty,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) unawaited(_leave());
          },
          child: Scaffold(
            backgroundColor: c.ground,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    _bar(box.maxWidth, _topBar(context, l10n)),
                    Expanded(
                      child: Center(
                        // Oyundaki alanın küçültülmüşü: oranlar birebir.
                        child: FittedBox(
                          child: SizedBox.fromSize(
                            size: box.biggest,
                            child: _canvas(c, l10n, box.biggest),
                          ),
                        ),
                      ),
                    ),
                    _bar(box.maxWidth, _tools(l10n, box.biggest)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Araçlar dar alanda (bölünmüş ekran) yana kaydırılır.
  Widget _bar(double width, Widget child) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: SizedBox(width: max(width, 560), child: child),
  );

  Widget _topBar(BuildContext context, RcLocalizations l10n) => Row(
    children: [
      IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.maybePop(context),
      ),
      Expanded(
        child: Text(
          padLayoutName(l10n, _e.layout),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      IconButton(
        tooltip: l10n.padUndo,
        icon: const Icon(Icons.undo),
        onPressed: _e.canUndo ? _e.undo : null,
      ),
      IconButton(
        tooltip: l10n.padReset,
        icon: const Icon(Icons.restart_alt),
        onPressed: () => _e.apply(_e.layout.reset()),
      ),
      IconButton(
        tooltip: l10n.padSettings,
        icon: const Icon(Icons.tune),
        onPressed: () => showRcDialog<void>(
          context: context,
          builder: (_) => _SettingsDialog(editor: _e),
        ),
      ),
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
        child: FilledButton(
          onPressed: _e.dirty ? _save : null,
          child: Text(l10n.save),
        ),
      ),
    ],
  );

  Widget _canvas(RcColors c, RcLocalizations l10n, Size area) => Listener(
    key: const Key('padEditorCanvas'),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      final hit = _hit(e.localPosition, area);
      if (hit == null || _drag != null) return;
      _drag = e.pointer;
      _e
        ..select(hit)
        ..beginDrag();
    },
    onPointerMove: (e) {
      if (e.pointer == _drag) _e.moveBy(e.localDelta, area, step: false);
    },
    onPointerUp: _endDrag,
    onPointerCancel: _endDrag,
    child: DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: c.muted)),
      child: CustomPaint(
        size: area,
        painter: PadPainter(
          layout: _e.layout,
          colors: c,
          l10n: l10n,
          selected: _e.selected,
          showHidden: _e.selected,
        ),
      ),
    ),
  );

  void _endDrag(PointerEvent e) {
    if (e.pointer != _drag) return;
    _drag = null;
    _e.endDrag();
  }

  PadControl? _hit(Offset p, Size area) {
    PadControl? best;
    var dist = double.infinity;
    for (final MapEntry(:key, :value) in _e.layout.rects(area).entries) {
      final d = (p - value.center).distance;
      if (value.inflate(8).contains(p) && d < dist) (best, dist) = (key, d);
    }
    // Seçili gizli parça da tutulabilir.
    if (best == null &&
        _e.place.hidden &&
        PadLayout.rectOf(_e.place, area).inflate(8).contains(p)) {
      return _e.selected;
    }
    return best;
  }

  Widget _tools(RcLocalizations l10n, Size area) {
    final p = _e.place;
    Widget b(String tip, IconData i, VoidCallback? f) =>
        IconButton(tooltip: tip, icon: Icon(i), onPressed: f);
    void move(double x, double y) =>
        _e.moveBy(Offset(x * area.width, y * area.height), area);
    const n = PadEditor.nudge;
    return Row(
      children: [
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            label: l10n.padEditorPart,
            child: DropdownButton<PadControl>(
              isExpanded: true,
              value: _e.selected,
              onChanged: (c) {
                if (c != null) _e.select(c);
              },
              items: [
                for (final c in PadControl.values)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      _e.layout.places[c]!.hidden
                          ? l10n.padHiddenPart(padControlName(l10n, c))
                          : padControlName(l10n, c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
        ),
        b(
          l10n.padSmaller,
          Icons.remove,
          p.scale > PadPlace.minScale
              ? () => _e.resize(-PadEditor.sizeStep)
              : null,
        ),
        b(
          l10n.padLarger,
          Icons.add,
          p.scale < PadPlace.maxScale
              ? () => _e.resize(PadEditor.sizeStep)
              : null,
        ),
        b(l10n.padLeft, Icons.arrow_left, () => move(-n, 0)),
        b(l10n.padRight, Icons.arrow_right, () => move(n, 0)),
        b(l10n.padUp, Icons.arrow_drop_up, () => move(0, -n)),
        b(l10n.padDown, Icons.arrow_drop_down, () => move(0, n)),
        b(
          p.hidden ? l10n.padShow : l10n.padHide,
          p.hidden ? Icons.visibility : Icons.visibility_off,
          _e.toggleHidden,
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog({required this.editor});
  final PadEditor editor;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.padSettings),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 480,
        child: ListenableBuilder(
          listenable: editor,
          builder: (context, _) {
            final l = editor.layout;
            String percent(double v) => l10n.percentValue((v * 100).round());
            return SingleChildScrollView(
              child: Column(
                children: [
                  _SliderRow(
                    title: l10n.padOpacity,
                    value: l.opacity,
                    min: PadLayout.minOpacity,
                    max: 1,
                    text: percent,
                    onChanged: (v) => editor.apply(l.copyWith(opacity: v)),
                  ),
                  _SliderRow(
                    title: l10n.padStickSens,
                    value: l.stickSens,
                    min: PadLayout.minSens,
                    max: PadLayout.maxSens,
                    text: percent,
                    onChanged: (v) => editor.apply(l.copyWith(stickSens: v)),
                  ),
                  if (l.usesTilt)
                    _SliderRow(
                      title: l10n.padTiltMax,
                      value: l.tiltMax,
                      min: PadLayout.minTilt,
                      max: PadLayout.maxTilt,
                      text: (v) => l10n.padDegrees(v.round()),
                      onChanged: (v) => editor.apply(l.copyWith(tiltMax: v)),
                    ),
                  if (l.usesGyro) ...[
                    _SliderRow(
                      title: l10n.padGyroSensX,
                      value: l.gyroSensX,
                      min: PadLayout.minGyro,
                      max: PadLayout.maxGyro,
                      text: percent,
                      onChanged: (v) => editor.apply(l.copyWith(gyroSensX: v)),
                    ),
                    _SliderRow(
                      title: l10n.padGyroSensY,
                      value: l.gyroSensY,
                      min: PadLayout.minGyro,
                      max: PadLayout.maxGyro,
                      text: percent,
                      onChanged: (v) => editor.apply(l.copyWith(gyroSensY: v)),
                    ),
                    SwitchRow(
                      title: l10n.padGyroAlways,
                      subtitle: l10n.padGyroAlwaysHint,
                      value: l.gyroAlways,
                      onChanged: (v) => editor.apply(l.copyWith(gyroAlways: v)),
                    ),
                  ],
                  if (l.usesGyro || l.profile == PadProfile.flight)
                    SwitchRow(
                      title: l10n.padInvertY,
                      value: l.invertY,
                      onChanged: (v) => editor.apply(l.copyWith(invertY: v)),
                    ),
                ],
              ),
            );
          },
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.padDone),
        ),
      ],
    );
  }
}

/// Kaydırma bitince tek adım olarak uygulanır.
class _SliderRow extends StatefulWidget {
  const _SliderRow({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.text,
    required this.onChanged,
  });
  final String title;
  final double value, min, max;
  final String Function(double) text;
  final ValueChanged<double> onChanged;

  @override
  State<_SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<_SliderRow> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = _drag ?? widget.value;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${widget.title}: ${widget.text(v)}'),
          Semantics(
            label: widget.title,
            child: Slider(
              value: v.clamp(widget.min, widget.max).toDouble(),
              min: widget.min,
              max: widget.max,
              semanticFormatterCallback: widget.text,
              onChanged: (x) => setState(() => _drag = x),
              onChangeEnd: (x) {
                setState(() => _drag = null);
                widget.onChanged(x);
              },
            ),
          ),
        ],
      ),
    );
  }
}
