import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../bluetooth_input/bt_touchpad.dart';
import '../../bluetooth_input/hid_reports.dart';
import '../../bluetooth_input/key_layouts.dart';
import '../../bluetooth_input/remote_input.dart';
import '../../l10n/rc_localizations.dart';
import '../../screen/input/input_event.dart';
import '../../screen/special_keys_bar.dart';
import '../../state/app_prefs.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../settings/look_settings.dart' show savePref;
import 'device_page.dart' show SectionBody;

/// Fare ve Klavye sekmeleri; [pad] verilirse üçüncüsü Kol. Yol (Wi-Fi ya da Bluetooth) [sender]'dadır.
class InputTabs extends StatefulWidget {
  const InputTabs({
    super.key,
    required this.sender,
    this.pad,
    this.initial = InputTab.mouse,
  });
  final RemoteInput sender;
  final Widget? pad;
  final InputTab initial;

  @override
  State<InputTabs> createState() => _InputTabsState();
}

enum InputTab { mouse, keyboard, pad }

class _InputTabsState extends State<InputTabs>
    with SingleTickerProviderStateMixin {
  late int _tab = widget.initial.index;
  late final _tabs = TabController(
    length: widget.pad == null ? 2 : 3,
    initialIndex: _tab,
    vsync: this,
  );

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_tabs.index == _tab) return;
      // Sekme değişince hiçbir tuş ya da düğme basılı kalmaz.
      widget.sender.releaseAll();
      setState(() => _tab = _tabs.index);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: MediaQuery.textScalerOf(context).scale(1) >= 1.4,
          tabs: [
            for (final t in [
              l10n.btMouse,
              l10n.btKeyboard,
              if (widget.pad != null) l10n.btPad,
            ])
              Tab(text: t),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: switch (_tab) {
            0 => _MouseTab(widget.sender),
            1 => _KeyboardTab(widget.sender),
            _ => widget.pad!,
          },
        ),
      ],
    );
  }
}

class _MouseTab extends StatefulWidget {
  const _MouseTab(this.sender);
  final RemoteInput sender;

  @override
  State<_MouseTab> createState() => _MouseTabState();
}

class _MouseTabState extends State<_MouseTab> {
  late final _touch = BtTouchpad(widget.sender);

  @override
  void dispose() {
    // Sekme değişirken yüzeyde kalan parmak sonradan tık üretmez.
    _touch.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final p = pagePadding(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(p, 0, p, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Semantics(
                label: l10n.btTouchpad,
                hint: l10n.btTouchpadHint,
                child: Listener(
                  key: const Key('btTouchpad'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) =>
                      _touch.down(e.pointer, e.localPosition, e.timeStamp),
                  onPointerMove: (e) => _touch.move(e.pointer, e.localPosition),
                  onPointerUp: (e) => _touch.up(e.pointer, e.timeStamp),
                  onPointerCancel: (_) => _touch.cancel(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border.all(color: c.line),
                      borderRadius: BorderRadius.circular(kBoxRadius),
                    ),
                    child: ExcludeSemantics(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              l10n.btTouchpadHint,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.muted),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (b, label) in [
                  (PcButton.left, l10n.btLeft),
                  (PcButton.right, l10n.btRight),
                ]) ...[
                  if (b == PcButton.right) const SizedBox(width: 12),
                  Expanded(
                    child: _HoldButton(
                      label: label,
                      onChanged: (down) => widget.sender.button(b, down),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Basılı tutulabilen fare düğmesi.
class _HoldButton extends StatefulWidget {
  const _HoldButton({required this.label, required this.onChanged});
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  int? _pointer;

  void _up(int pointer) {
    // Parmak basılıyken sekme değişmiş olabilir; düğmeyi sayfa zaten bıraktı.
    if (pointer != _pointer || !mounted) return;
    setState(() => _pointer = null);
    widget.onChanged(false);
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final down = _pointer != null;
    return Semantics(
      button: true,
      label: widget.label,
      onTap: () => widget
        ..onChanged(true)
        ..onChanged(false),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_pointer != null) return;
          setState(() => _pointer = e.pointer);
          widget.onChanged(true);
        },
        onPointerUp: (e) => _up(e.pointer),
        onPointerCancel: (e) => _up(e.pointer),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: down ? c.accent : c.selected,
            borderRadius: BorderRadius.circular(kButtonRadius),
          ),
          child: ExcludeSemantics(
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: down ? c.onAccent : c.onSelected),
            ),
          ),
        ),
      ),
    );
  }
}

/// Yazı alanındaki görünmez yer tutucu: silme tuşu onu siler.
const _sentinel = '\u200B';
const _empty = TextEditingValue(
  text: _sentinel,
  selection: TextSelection.collapsed(offset: 1),
);

class _KeyboardTab extends ConsumerStatefulWidget {
  const _KeyboardTab(this.sender);
  final RemoteInput sender;

  @override
  ConsumerState<_KeyboardTab> createState() => _KeyboardTabState();
}

class _KeyboardTabState extends ConsumerState<_KeyboardTab> {
  static final _codes = {for (final e in kHidUsages.entries) e.value: e.key};

  late final _mods = StickyModifiers((e) {
    if (e case InputKey(:final code, :final down)) {
      widget.sender.key(code, down);
    }
  });
  final _ctl = TextEditingController.fromValue(_empty);
  Set<String> _missing = const {};

  @override
  void dispose() {
    _mods.dispose();
    _ctl.dispose();
    super.dispose();
  }

  void _onText(String v) {
    if (v == _sentinel) return;
    if (v.isEmpty) {
      _mods.press('Backspace');
    } else {
      final text = v.replaceAll(_sentinel, '');
      if (text.isNotEmpty) _type(text);
    }
    _ctl.value = _empty;
  }

  void _type(String text) {
    final layout = ref.read(appPrefsProvider).btKeyLayout;
    // Değiştirici etkinken ilk karakter kısayol olarak gider (Ctrl+C); tuşu PC'nin düzeni
    // belirler. "Bir kez" olanlar onunla biter, gerisi düz yazılır.
    if (_mods.anyActive) {
      final first = String.fromCharCode(text.runes.first);
      final s = strokesFor(layout, first);
      final code = s?.length == 1 ? _codes[s!.single.usage] : null;
      if (code != null) {
        _shortcut(code, s!.single);
        text = text.substring(first.length);
        if (text.isEmpty) return;
      }
    }
    final missing = widget.sender.type(layout, text);
    if (missing.isNotEmpty || _missing.isNotEmpty) {
      setState(() => _missing = missing);
    }
  }

  /// Simgenin kendi Shift ya da AltGr'si de basılır (Ctrl + `+`); harfte büyüklük sayılmaz.
  void _shortcut(String code, KeyStroke s) {
    final own =
        [
          if (!s.letter && s.mods & HidMod.shift != 0) 'ShiftLeft',
          if (s.mods & HidMod.altGr != 0) 'AltRight',
        ]..removeWhere(
          (c) =>
              StickyModifiers.codes.contains(c) && _mods.of(c) != ModState.off,
        );
    for (final c in own) {
      widget.sender.key(c, true);
    }
    _mods.press(code);
    for (final c in own) {
      widget.sender.key(c, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final layout = ref.watch(appPrefsProvider.select((p) => p.btKeyLayout));
    return SectionBody(
      children: [
        const SizedBox(height: 4),
        TextField(
          key: const Key('btTyping'),
          controller: _ctl,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          enableInteractiveSelection: false,
          keyboardType: TextInputType.multiline,
          maxLines: null,
          decoration: InputDecoration(
            labelText: l10n.btTypeLabel,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            helperText: l10n.btTypeHint,
            helperMaxLines: 3,
          ),
          onChanged: _onText,
        ),
        if (_missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                l10n.btMissing(_missing.join(' ')),
                style: TextStyle(color: RcColors.of(context).danger),
              ),
            ),
          ),
        const SizedBox(height: 12),
        SpecialKeysBar(mods: _mods),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SoftButton(
                icon: Icons.backspace_outlined,
                label: l10n.btBackspace,
                onPressed: () => _mods.press('Backspace'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SoftButton(
                icon: Icons.keyboard_return,
                label: l10n.btEnter,
                onPressed: () => _mods.press('Enter'),
              ),
            ),
          ],
        ),
        if (widget.sender.usesLayout) ...[
          const SizedBox(height: 20),
          SettingsGroup(
            children: [
              ChoiceRow<BtKeyLayout>(
                title: l10n.btLayout,
                subtitle: l10n.btLayoutHint,
                options: {
                  BtKeyLayout.turkishQ: l10n.btLayoutTr,
                  BtKeyLayout.usEnglish: l10n.btLayoutUs,
                },
                value: layout,
                onChanged: (v) =>
                    savePref(context, ref, (p) => p.copyWith(btKeyLayout: v)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
