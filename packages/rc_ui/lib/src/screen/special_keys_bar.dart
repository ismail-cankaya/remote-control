import 'package:material_ui/material_ui.dart';

import 'input/input_event.dart';

/// Değiştirici durumu: kapalı, bir sonraki tuşa uygulanacak, kilitli (basılı tutuluyor).
enum ModState { off, once, locked }

/// Ctrl, Alt, Shift, Win yapışkan değiştiricileri. Bir dokunuş bir sonraki tuşa uygulanır;
/// [doubleTap] içinde ikinci dokunuş kilitler (tuş PC'de basılı kalır); kilitliyken
/// dokunuş bırakır.
class StickyModifiers extends ChangeNotifier {
  StickyModifiers(this._send);
  final void Function(InputEvent) _send;

  static const codes = ['ControlLeft', 'AltLeft', 'ShiftLeft', 'MetaLeft'];
  static const doubleTap = Duration(milliseconds: 350);

  final _state = {for (final c in codes) c: ModState.off};
  final _lastTap = <String, DateTime>{};

  ModState of(String code) => _state[code]!;
  bool get anyActive => _state.values.any((s) => s != ModState.off);

  void tap(String code, [DateTime? now]) {
    now ??= DateTime.now();
    final last = _lastTap[code];
    _lastTap[code] = now;
    switch (_state[code]!) {
      case ModState.off:
        _state[code] = ModState.once;
      case ModState.once:
        if (last != null && now.difference(last) <= doubleTap) {
          _state[code] = ModState.locked;
          _send(InputKey(code, true));
        } else {
          _state[code] = ModState.off;
        }
      case ModState.locked:
        _state[code] = ModState.off;
        _send(InputKey(code, false));
    }
    notifyListeners();
  }

  /// Bir tuş basımını ([code]) etkin değiştiricilerle gönderir; "bir kez" olanlar kapanır.
  void press(String code) {
    final once = [
      for (final c in codes)
        if (_state[c] == ModState.once) c,
    ];
    for (final c in once) {
      _send(InputKey(c, true));
    }
    _send(InputKey(code, true));
    _send(InputKey(code, false));
    for (final c in once.reversed) {
      _send(InputKey(c, false));
      _state[c] = ModState.off;
    }
    if (once.isNotEmpty) notifyListeners();
  }

  /// Kilitli değiştiricileri bırakır (yayın biterken).
  void releaseAll() {
    for (final c in codes) {
      if (_state[c] == ModState.locked) _send(InputKey(c, false));
      _state[c] = ModState.off;
    }
    notifyListeners();
  }
}

/// Alt özel tuş çubuğu (kaydırılabilir).
class SpecialKeysBar extends StatelessWidget {
  const SpecialKeysBar({super.key, required this.mods});
  final StickyModifiers mods;

  static const _modLabels = {
    'ControlLeft': 'Ctrl',
    'AltLeft': 'Alt',
    'ShiftLeft': 'Shift',
    'MetaLeft': 'Win',
  };

  static final _keys = <(String, String)>[
    ('Esc', 'Escape'),
    ('Tab', 'Tab'),
    ('←', 'ArrowLeft'),
    ('↑', 'ArrowUp'),
    ('↓', 'ArrowDown'),
    ('→', 'ArrowRight'),
    ('Home', 'Home'),
    ('End', 'End'),
    ('PgUp', 'PageUp'),
    ('PgDn', 'PageDown'),
    ('Del', 'Delete'),
    for (var i = 1; i <= 12; i++) ('F$i', 'F$i'),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: mods,
      builder: (context, _) => SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          children: [
            for (final MapEntry(key: code, value: label) in _modLabels.entries)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FilterChip(
                  label: Text(label),
                  selected: mods.of(code) != ModState.off,
                  avatar: mods.of(code) == ModState.locked
                      ? Icon(
                          Icons.lock,
                          size: 14,
                          color: cs.onSecondaryContainer,
                        )
                      : null,
                  showCheckmark: false,
                  onSelected: (_) => mods.tap(code),
                ),
              ),
            const VerticalDivider(width: 12),
            for (final (label, code) in _keys)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ActionChip(
                  label: Text(label),
                  onPressed: () => mods.press(code),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
