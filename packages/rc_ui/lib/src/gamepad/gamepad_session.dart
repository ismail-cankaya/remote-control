import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screen/screen_peer.dart' show PeerState;
import '../state/agent_session.dart';
import '../state/app_prefs.dart';
import '../state/panel_providers.dart';
import '../state/reconnect.dart';
import 'gamepad_peer.dart';
import 'pad_device.dart';
import 'pad_sender.dart';

/// [interrupted]: bağlantı koptu, kol kendiliğinden yeniden açılacak.
enum PadPhase { idle, connecting, live, interrupted, stopped, error }

/// Yerel durdurma nedeni: uygulama arka plana geçti.
const kPadPaused = 'paused';

/// Kol canlıyken kopunca (kontrol bağlantısı sürüyorsa) yeniden deneme.
const kPadRetryDelay = Duration(seconds: 1);
const kPadRetries = 5;

/// Kol ekranının sürdüğü bağlantı: Wi-Fi ([GamepadSessionNotifier]) ya da Bluetooth.
abstract interface class PadLink {
  Future<void> start();
  void send(PadReport r);
  Future<void> stop([String reason]);
}

class PadSessionState {
  const PadSessionState({
    this.phase = PadPhase.idle,
    this.player,
    this.reason,
    this.error,
    this.canRetry = true,
  });
  final PadPhase phase;
  final int? player;

  /// Durma nedeni (protokol §5.15 ya da [kPadPaused]).
  final String? reason;
  final Object? error;

  /// Durmuşken "Yeniden bağlan" işe yarar.
  final bool canRetry;
}

/// Bir PC'deki kolun ömrü: sinyalleşme, WebRTC eşi, gönderim ve titreşim.
class GamepadSessionNotifier extends Notifier<PadSessionState>
    implements PadLink {
  GamepadSessionNotifier(this.deviceId);
  final String deviceId;

  GamepadPeer? _peer;
  PadSender? _sender;
  AgentSession? _session;
  String? _id;
  final _subs = <StreamSubscription<Object?>>[];
  late PadVibrator _vibrator;
  Timer? _retry;
  int _retries = 0;

  /// Kol bu ekranda en az bir kez çalıştı: ilk kurulum hatasında yinelemeden neden gösterilir.
  bool _wasLive = false;

  /// Kolun son durumu: bağlanınca basılı tutulan düğmeler hemen gider.
  PadReport _report = PadReport.neutral;

  /// Süren denemenin kuşağı; geçersizleşen denemenin geç sonucu yok sayılır.
  int _gen = 0;

  @override
  PadSessionState build() {
    _vibrator = PadVibrator(ref.read(padDeviceProvider));
    ref.listen(
      appPrefsProvider.select((p) => p.padVibration),
      (_, on) => _vibrator.enabled = on,
      fireImmediately: true,
    );
    ref.listen(linkStatusProvider(deviceId), _onLink);
    ref.onDispose(() {
      _gen++;
      _retry?.cancel();
      unawaited(_teardown(remote: true));
    });
    return const PadSessionState();
  }

  void _onLink(LinkStatus? prev, LinkStatus next) {
    if (!ref.mounted) return;
    final p = state.phase;
    if (next.reconnecting) {
      if (p == PadPhase.connecting || p == PadPhase.live) {
        _gen++;
        state = const PadSessionState(phase: PadPhase.interrupted);
        unawaited(_teardown(remote: false));
      }
      _retry?.cancel();
    } else if (p == PadPhase.interrupted) {
      _retries = 0;
      unawaited(start());
    }
  }

  @override
  Future<void> start() async {
    if (state.phase == PadPhase.connecting || state.phase == PadPhase.live) {
      return;
    }
    _retry?.cancel();
    final gen = ++_gen;
    bool stale() => !ref.mounted || gen != _gen;
    state = const PadSessionState(phase: PadPhase.connecting);
    try {
      final s = await ref.read(agentSessionProvider(deviceId).future);
      _session = s;
      if (stale()) return;
      final offer = await s.gamepadStart();
      if (stale()) {
        // Ekrandan çıkıldı: PC'de sahipsiz kol kalmasın.
        unawaited(s.gamepadStop(offer.id).catchError((Object _) {}));
        return;
      }
      _id = offer.id;
      final peer = _peer = ref.read(gamepadPeerFactoryProvider)();
      _subs
        ..add(
          s.gamepadStopped.listen((e) {
            if (e.id == offer.id) _lost(e.reason, remote: false);
          }),
        )
        ..add(peer.rumble.listen(_vibrator.onRumble))
        ..add(
          peer.state.listen((p) {
            if (stale()) return;
            switch (p) {
              case PeerState.connected:
                _sender ??= PadSender(peer.send)..update(_report);
                _retries = 0;
                _wasLive = true;
                state = PadSessionState(
                  phase: PadPhase.live,
                  player: offer.player,
                );
              case PeerState.disconnected:
                _vibrator.stop();
              case PeerState.failed || PeerState.closed:
                _lost('ice', remote: true);
              case PeerState.connecting:
                break;
            }
          }),
        );
      final answer = await peer.answer(offer.sdp);
      if (stale()) return;
      await s.gamepadAnswer(offer.id, answer);
    } catch (e) {
      if (stale()) return;
      _gen++;
      state = PadSessionState(phase: PadPhase.error, error: e);
      await _teardown(remote: true);
    }
  }

  /// WebRTC koptu ya da PC kolu çıkardı. Ağ kopması kısa sürebilir: yeniden denenir.
  void _lost(String reason, {required bool remote}) {
    if (!ref.mounted) return;
    _gen++;
    unawaited(_teardown(remote: remote));
    if (reason == 'ice' && _wasLive && _retries < kPadRetries) {
      _retries++;
      state = const PadSessionState(phase: PadPhase.interrupted);
      if (!ref.read(linkStatusProvider(deviceId)).reconnecting) {
        _retry = Timer(kPadRetryDelay, () => unawaited(start()));
      }
      return;
    }
    state = PadSessionState(phase: PadPhase.stopped, reason: reason);
  }

  /// Kolun yeni durumu; canlı değilken bağlanınca gider.
  @override
  void send(PadReport r) {
    _report = r;
    _sender?.update(r);
  }

  /// Düğmeleri bırakır ve kolu PC'den çıkarır.
  @override
  Future<void> stop([String reason = 'client']) async {
    if (state.phase == PadPhase.stopped || state.phase == PadPhase.idle) return;
    _gen++;
    _retry?.cancel();
    _retries = 0;
    state = PadSessionState(phase: PadPhase.stopped, reason: reason);
    await _teardown(remote: true);
  }

  Future<void> _teardown({required bool remote}) async {
    _sender?.close();
    _sender = null;
    _vibrator.stop();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    final peer = _peer, id = _id;
    _peer = null;
    _id = null;
    if (remote && id != null) {
      try {
        await _session?.gamepadStop(id);
      } catch (_) {} // kol zaten çıkmış olabilir
    }
    await peer?.close();
  }
}

final gamepadSessionProvider = NotifierProvider.autoDispose
    .family<GamepadSessionNotifier, PadSessionState, String>(
      GamepadSessionNotifier.new,
    );

/// PC'deki sürücünün durumu (Oyun kolu sayfası).
final gamepadStatusProvider = FutureProvider.autoDispose
    .family<GamepadStatus, String>((ref, deviceId) async {
      final s = await ref.watch(agentSessionProvider(deviceId).future);
      return s.gamepadStatus();
    }, retry: (_, _) => null);
