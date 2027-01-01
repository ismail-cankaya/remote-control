import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../bluetooth_input/bt_device.dart';
import '../bluetooth_input/bt_input_session.dart';
import '../bluetooth_input/bt_sender.dart';
import '../gamepad/gamepad_screen.dart';
import '../gamepad/pad_device.dart';
import '../l10n/rc_localizations.dart';
import '../state/app_prefs.dart';
import '../theme/rc_colors.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'device/device_page.dart' show SectionBody;
import 'device/gamepad_page.dart';
import 'device/input_tabs.dart';

/// [computer]'a (Windows adı) Bluetooth'tan fare, klavye ve kol olur; null ise bilgisayar sayfada
/// seçilir.
Future<void> openBluetoothInput(
  BuildContext context, {
  String? computer,
  String? title,
  InputTab tab = InputTab.mouse,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        BluetoothInputPage(computer: computer, title: title, tab: tab),
  ),
);

/// Telefonu Bluetooth klavye, fare ve kol yapan sayfa (ADR-0041). Bağlı değilken durumu ve
/// eşlenmiş bilgisayarları, bağlıyken Fare, Klavye ve Kol sekmelerini gösterir.
class BluetoothInputPage extends ConsumerStatefulWidget {
  const BluetoothInputPage({
    super.key,
    this.computer,
    this.title,
    this.tab = InputTab.mouse,
  });

  /// Bilgisayarın Windows'taki adı. Verilirse kullanıcı onu seçmiş demektir: eşli olanlarda
  /// bulununca kendiliğinden bağlanılır.
  final String? computer;
  final String? title;
  final InputTab tab;

  @override
  ConsumerState<BluetoothInputPage> createState() => _BluetoothInputPageState();
}

class _BluetoothInputPageState extends ConsumerState<BluetoothInputPage> {
  late final PadDevice _pad;
  late final BtSender _sender = ref.read(btInputProvider.notifier).sender;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    _pad = ref.read(padDeviceProvider);
    ref.listenManual(
      // Ekran kapanırsa kayıt silinir; eşleme sırasında olursa Windows telefonu klavyesiz kaydeder.
      btInputProvider.select(
        (s) => switch (s.phase) {
          BtPhase.ready || BtPhase.connecting => true,
          BtPhase.connected => !ref.read(appPrefsProvider).btBackground,
          _ => false,
        },
      ),
      (_, on) => unawaited(_pad.keepScreenOn(on)),
    );
    if (widget.computer case final name?) {
      ref.listenManual(btInputProvider, (_, s) => _connect(name, s));
    }
  }

  /// Bir kez: kullanıcı keserse ya da bağlanılamazsa yeniden denemek onundur.
  void _connect(String name, BtInputState s) {
    if (_tried || s.phase != BtPhase.ready) return;
    _tried = true;
    final host = btComputerNamed(name, s.hosts);
    if (host == null || s.pending != null) return;
    unawaited(ref.read(btInputDeviceProvider)!.connect(host.address));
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
        title: widget.title ?? widget.computer ?? l10n.btTitle,
        help: 'bluetooth-keyboard',
        subtitle: connected
            ? Semantics(
                liveRegion: true,
                child: Text(
                  l10n.btConnected(_hostName(l10n, s.host)),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: RcColors.of(context).muted),
                ),
              )
            : widget.computer == null
            ? null
            : Text(
                l10n.presenceBluetooth,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: RcColors.of(context).muted),
              ),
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
        child: connected
            ? InputTabs(
                sender: _sender,
                pad: _PadTab(_sender),
                initial: widget.tab,
              )
            : _Status(s),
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
      SettingsGroup(
        children: [
          SwitchRow(
            title: l10n.btBackground,
            subtitle: l10n.btBackgroundHint,
            value: ref.watch(appPrefsProvider.select((p) => p.btBackground)),
            onChanged: (v) => ref
                .read(appPrefsProvider.notifier)
                .change((p) => p.copyWith(btBackground: v)),
          ),
        ],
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
