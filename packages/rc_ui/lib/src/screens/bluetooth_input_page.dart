import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../bluetooth_input/bt_device.dart';
import '../bluetooth_input/bt_input_session.dart';
import '../bluetooth_input/bt_sender.dart';
import '../bluetooth_input/bt_touchpad.dart';
import '../bluetooth_input/hid_reports.dart';
import '../bluetooth_input/key_layouts.dart';
import '../gamepad/gamepad_screen.dart';
import '../gamepad/pad_device.dart';
import '../l10n/rc_localizations.dart';
import '../screen/input/input_event.dart';
import '../screen/special_keys_bar.dart';
import '../state/app_prefs.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'device/device_page.dart' show SectionBody;
import 'device/gamepad_page.dart';
import 'settings/look_settings.dart' show savePref;

/// Telefonu Bluetooth klavye, fare ve kol yapan sayfa (ADR-0041). Bağlı değilken durumu ve
/// eşlenmiş bilgisayarları, bağlıyken Fare, Klavye ve Kol sekmelerini gösterir.
class BluetoothInputPage extends ConsumerStatefulWidget {
  const BluetoothInputPage({super.key});

  @override
  ConsumerState<BluetoothInputPage> createState() => _BluetoothInputPageState();
}

class _BluetoothInputPageState extends ConsumerState<BluetoothInputPage> {
  late final PadDevice _pad;

  @override
  void initState() {
    super.initState();
    _pad = ref.read(padDeviceProvider);
    ref.listenManual(
      // Ekran kapanırsa kayıt silinir; eşleme sırasında olursa Windows telefonu klavyesiz kaydeder.
      btInputProvider.select(
        (s) => switch (s.phase) {
          BtPhase.ready || BtPhase.connecting || BtPhase.connected => true,
          _ => false,
        },
      ),
      (_, on) => unawaited(_pad.keepScreenOn(on)),
    );
  }

  @override
  void dispose() {
    unawaited(_pad.keepScreenOn(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final s = ref.watch(btInputProvider);
    final connected = s.phase == BtPhase.connected;
    return Scaffold(
      body: PageFrame(
        title: l10n.btTitle,
        subtitle: connected
            ? Semantics(
                liveRegion: true,
                child: Text(
                  l10n.btConnected(_hostName(l10n, s.host)),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: RcColors.of(context).muted),
                ),
              )
            : null,
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l10n.goBack,
          onPressed: () => Navigator.maybePop(context),
        ),
        actions: [
          if (connected)
            SquareButton(
              icon: Icons.bluetooth_disabled,
              tooltip: l10n.btDisconnect,
              onPressed: () => ref.read(btInputProvider.notifier).disconnect(),
            ),
        ],
        child: connected ? const _Controls() : _Status(s),
      ),
    );
  }
}

String _hostName(RcLocalizations l10n, BtHost? h) =>
    h == null || h.name.isEmpty ? l10n.btUnnamed : h.name;

// --- bağlı değilken ---

class _Status extends ConsumerStatefulWidget {
  const _Status(this.state);
  final BtInputState state;

  @override
  ConsumerState<_Status> createState() => _StatusState();
}

class _StatusState extends ConsumerState<_Status> {
  bool _others = false;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final device = ref.watch(btInputDeviceProvider)!;
    final s = widget.state;
    return SectionBody(
      children: switch (s.phase) {
        BtPhase.starting => [_progress(l10n.btStarting)],
        BtPhase.unsupported => [
          _box(Icons.info_outline, l10n.btUnsupported, l10n.btUnsupportedHint),
        ],
        BtPhase.permission => [
          _box(Icons.lock_outline, l10n.btPermission, l10n.btPermissionHint, [
            _button(l10n.btPermissionButton, device.requestPermission),
          ]),
        ],
        BtPhase.off => [
          _box(Icons.bluetooth_disabled, l10n.btOff, l10n.btOffHint, [
            _button(l10n.btOffButton, device.enableBluetooth),
          ]),
        ],
        BtPhase.failed => [
          _box(Icons.error_outline, l10n.btFailed, l10n.btFailedHint, [
            _button(l10n.retry, device.retry),
          ]),
        ],
        BtPhase.connecting => [
          _progress(
            l10n.btConnecting(_hostName(l10n, s.host)),
            _button(l10n.cancel, device.disconnect),
          ),
        ],
        _ => _ready(l10n, device, s),
      },
    );
  }

  List<Widget> _ready(
    RcLocalizations l10n,
    BtInputDevice device,
    BtInputState s,
  ) {
    final computers = s.hosts.where((h) => h.computer).toList();
    final others = s.hosts.where((h) => !h.computer).toList();
    final last = s.host;
    Widget row(BtHost h, IconData icon) => NavRow(
      icon: icon,
      title: _hostName(l10n, h),
      onTap: () => unawaited(device.connect(h.address)),
    );
    return [
      if (s.pending case final p?) ...[
        _box(
          Icons.bluetooth_connected,
          l10n.btPending(_hostName(l10n, p)),
          l10n.btPendingHint,
          [
            FilledButton(
              onPressed: () => unawaited(device.answer(true)),
              child: Text(l10n.btPendingYes),
            ),
            _button(l10n.btPendingNo, () => device.answer(false)),
          ],
        ),
        const SizedBox(height: 20),
      ],
      if (s.notice case final n?) ...[
        switch (n) {
          BtNotice.connectFailed => _box(
            Icons.error_outline,
            l10n.btConnectFailed,
            l10n.btConnectFailedHint,
          ),
          BtNotice.refused => _box(
            Icons.link_off,
            l10n.btRefused,
            l10n.btRefusedHint,
          ),
          BtNotice.lost => _box(
            Icons.error_outline,
            l10n.btLost,
            l10n.btLostHint,
          ),
        },
        const SizedBox(height: 20),
      ],
      if (last != null) ...[
        FilledButton.icon(
          icon: const Icon(Icons.bluetooth),
          label: Text(l10n.btConnectLast(_hostName(l10n, last))),
          onPressed: () => unawaited(device.connect(last.address)),
        ),
        const SizedBox(height: 20),
      ],
      SettingsGroup(
        title: l10n.btComputers,
        children: [
          if (computers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.btNoComputers),
            ),
          for (final h in computers) row(h, Icons.computer),
        ],
      ),
      if (others.isNotEmpty)
        _others
            ? SettingsGroup(
                title: l10n.btOthers,
                children: [for (final h in others) row(h, Icons.bluetooth)],
              )
            : Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () => setState(() => _others = true),
                    child: Text(l10n.btShowOthers),
                  ),
                ),
              ),
      GroupTitle(l10n.btAdd),
      RcBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.btAddOld),
            for (final t in [
              l10n.btAdd1,
              l10n.btAdd2,
              l10n.btAdd3,
              l10n.btAdd4,
            ])
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(t)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _button(l10n.btSettings, device.openSettings),
                _button(l10n.btDiscoverable, device.discoverable),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Text(
        l10n.btSafety,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: RcColors.of(context).muted),
      ),
    ];
  }

  Widget _button(String label, Future<void> Function() f) =>
      SoftButton(label: label, onPressed: () => unawaited(f()));

  Widget _box(
    IconData icon,
    String title,
    String text, [
    List<Widget> buttons = const [],
  ]) => Semantics(
    liveRegion: true,
    child: RcBox(
      icon: icon,
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text(text),
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 8, children: buttons),
          ],
        ],
      ),
    ),
  );

  Widget _progress(String text, [Widget? button]) => RcBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(liveRegion: true, child: Text(text)),
        const SizedBox(height: 12),
        const LinearProgressIndicator(),
        if (button != null) ...[const SizedBox(height: 12), button],
      ],
    ),
  );
}

// --- bağlıyken ---

class _Controls extends ConsumerStatefulWidget {
  const _Controls();

  @override
  ConsumerState<_Controls> createState() => _ControlsState();
}

class _ControlsState extends ConsumerState<_Controls>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);
  late final BtSender _sender = ref.read(btInputProvider.notifier).sender;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_tabs.index == _tab) return;
      // Sekme değişince hiçbir tuş ya da düğme basılı kalmaz.
      _sender.releaseAll();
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
            for (final t in [l10n.btMouse, l10n.btKeyboard, l10n.btPad])
              Tab(text: t),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: switch (_tab) {
            0 => _MouseTab(_sender),
            1 => _KeyboardTab(_sender),
            _ => _PadTab(_sender),
          },
        ),
      ],
    );
  }
}

class _MouseTab extends StatefulWidget {
  const _MouseTab(this.sender);
  final BtSender sender;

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
  final BtSender sender;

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
    );
  }
}

class _PadTab extends ConsumerWidget {
  const _PadTab(this.sender);
  final BtSender sender;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    return SectionBody(
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.sports_esports),
          label: Text(l10n.padOpen),
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => GamepadScreen.bluetooth(
                  layout: ref.read(selectedPadLayoutProvider),
                ),
              ),
            );
            sender.releaseAll();
          },
        ),
        const SizedBox(height: 12),
        Text(
          l10n.btPadHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: RcColors.of(context).muted),
        ),
        const SizedBox(height: 20),
        const PadLayoutPicker(),
      ],
    );
  }
}
