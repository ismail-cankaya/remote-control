import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../gamepad/gamepad_session.dart';
import '../state/app_prefs.dart';
import 'bt_device.dart';
import 'bt_sender.dart';

/// Kolun durma nedeni: Bluetooth bağlantısı yok.
const kPadBluetooth = 'bluetooth';
const kPadBluetoothOff = 'bluetooth_off';
const kPadBluetoothFailed = 'bluetooth_failed';
const kPadBluetoothPermission = 'bluetooth_permission';

/// "Bluetooth ile kumanda" sayfasının ömrü: açılınca telefonu klavye olarak kaydeder,
/// kapanınca tuşları bırakıp kaydı siler (ADR-0041).
class BtInputSession extends Notifier<BtInputState> {
  late final BtInputDevice _device = ref.read(btInputDeviceProvider)!;

  /// Girdinin gideceği yer; bağlı değilken gelenleri atar.
  late final sender = BtSender(
    _device.send,
    // Rapor gitmiyorsa tuş basılı kalabilir: bağlantı kesilir.
    onStuck: () => unawaited(_device.disconnect()),
  );
  String? _to;

  @override
  BtInputState build() {
    final sub = _device.states.listen(_on);
    ref.listen(
      appPrefsProvider.select((p) => p.btBackground),
      (_, on) => unawaited(_device.setBackground(on)),
      fireImmediately: true,
    );
    unawaited(_device.open(host: ref.read(appPrefsProvider).btHost));
    ref.onDispose(() {
      unawaited(sub.cancel());
      sender.open = false;
      unawaited(_device.close());
    });
    return const BtInputState();
  }

  void _on(BtInputState s) {
    if (!ref.mounted) return;
    final to = s.phase == BtPhase.connected ? s.host?.address : null;
    if (to != _to) {
      _to = to;
      sender.open = false;
      if (to != null) {
        ref
            .read(appPrefsProvider.notifier)
            .changeQuietly((p) => p.copyWith(btHost: to));
      }
    }
    sender
      ..open = s.phase == BtPhase.connected
      ..capsLock = s.capsLock;
    state = s;
  }

  Future<void> disconnect() => _device.disconnect();
}

final btInputProvider =
    NotifierProvider.autoDispose<BtInputSession, BtInputState>(
      BtInputSession.new,
    );

/// Kol ekranının Bluetooth bağlantısı. Bağlantıyı sayfa kurar; burada yalnız izlenir ve
/// kopunca aynı bilgisayara yeniden bağlanılır.
class BtPadLink extends Notifier<PadSessionState> implements PadLink {
  PadReport _report = PadReport.neutral;

  @override
  PadSessionState build() {
    final (phase, hasHost) = ref.watch(
      btInputProvider.select((s) => (s.phase, s.host != null)),
    );
    final sender = ref.read(btInputProvider.notifier).sender;
    // Kol ekranı nasıl kapanırsa kapansın PC'de çubuk ya da düğme basılı kalmaz.
    ref.onDispose(() => sender.pad(PadReport.neutral));
    switch (phase) {
      case BtPhase.connected:
        // Kopma sırasında basılı kalan düğmeler yeniden bağlanınca gider.
        sender.pad(_report);
        return const PadSessionState(phase: PadPhase.live);
      case BtPhase.starting || BtPhase.connecting:
        return const PadSessionState(phase: PadPhase.connecting);
      default:
        return PadSessionState(
          phase: PadPhase.stopped,
          reason: switch (phase) {
            BtPhase.off => kPadBluetoothOff,
            BtPhase.failed => kPadBluetoothFailed,
            BtPhase.permission => kPadBluetoothPermission,
            _ => kPadBluetooth,
          },
          canRetry: switch (phase) {
            BtPhase.unsupported => false,
            BtPhase.ready => hasHost,
            _ => true,
          },
        );
    }
  }

  @override
  Future<void> start() async {
    final s = ref.read(btInputProvider);
    final device = ref.read(btInputDeviceProvider)!;
    switch (s.phase) {
      case BtPhase.ready:
        if (s.host case final h?) await device.connect(h.address);
      case BtPhase.off:
        await device.enableBluetooth();
      case BtPhase.failed:
        await device.retry();
      case BtPhase.permission:
        await device.requestPermission();
      default:
    }
  }

  @override
  void send(PadReport r) {
    _report = r;
    ref.read(btInputProvider.notifier).sender.pad(r);
  }

  /// Arka planda bırakma ve kaydı silme Android tarafındadır.
  @override
  Future<void> stop([String reason = 'client']) async {}
}

final btPadProvider = NotifierProvider.autoDispose<BtPadLink, PadSessionState>(
  BtPadLink.new,
);
