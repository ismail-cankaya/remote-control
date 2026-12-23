import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screen/screen_peer.dart';
import '../screen/webrtc_screen_peer.dart';
import '../state/agent_session.dart';
import '../state/app_prefs.dart';
import '../state/panel_providers.dart';
import '../state/reconnect.dart';
import 'virtual_camera.dart';

/// Kamera görüntüsünü alan eş; giriş göndermez.
abstract class CameraPeer implements ScreenPeer {
  /// Gelen görüntü izinin kimliği; iz gelmeden null.
  String? get videoTrackId;
}

/// Testlerde sahtesiyle değiştirilir.
final cameraPeerFactoryProvider = Provider<CameraPeer Function()>(
  (ref) => WebRtcScreenPeer.new,
);

/// Görüntünün bütün uygulamalardaki kamerası.
enum SharedCamera { off, starting, on, denied, failed }

enum CameraViewPhase { idle, connecting, live, stopped, error }

/// Bağlantı kurulup kare gelmezse kullanıcıya söylenir.
const kCameraNoVideoAfter = Duration(seconds: 8);

class CameraViewState {
  const CameraViewState({
    this.phase = CameraViewPhase.idle,
    this.settings,
    this.stats,
    this.stopReason,
    this.error,
    this.noVideo = false,
    this.shared = SharedCamera.off,
  });
  final CameraViewPhase phase;
  final CameraSettings? settings;
  final ScreenStats? stats;

  /// [CameraStopped.reason] ya da `client` (bu bilgisayardan kapatıldı).
  final String? stopReason;
  final Object? error;
  final bool noVideo;
  final SharedCamera shared;

  bool get active =>
      phase == CameraViewPhase.connecting || phase == CameraViewPhase.live;

  CameraViewState copyWith({
    CameraViewPhase? phase,
    CameraSettings? settings,
    ScreenStats? stats,
    bool? noVideo,
    SharedCamera? shared,
  }) => CameraViewState(
    phase: phase ?? this.phase,
    settings: settings ?? this.settings,
    stats: stats ?? this.stats,
    noVideo: noVideo ?? this.noVideo,
    shared: shared ?? this.shared,
  );
}

/// Sanal kamerada görüntüsü olan telefon; aynı anda tek telefon gösterilir.
class _SharedOwner extends Notifier<String?> {
  @override
  String? build() => null;

  void take(String deviceId) => state = deviceId;
  void release(String deviceId) {
    if (ref.mounted && state == deviceId) state = null;
  }
}

final _sharedOwnerProvider = NotifierProvider<_SharedOwner, String?>(
  _SharedOwner.new,
);

/// Bir telefonun kamera görüntüsü. Görüntü sürerken başka sayfaya geçilse de yaşar (sanal
/// kamera kesilmesin); kapanınca telefondaki kamera da kapanır. Bağlantı kopunca yeniden
/// başlatılmaz: kamerayı yalnız telefondaki kullanıcı açar (ADR-0061).
class CameraSessionNotifier extends Notifier<CameraViewState> {
  CameraSessionNotifier(this.deviceId);
  final String deviceId;

  CameraPeer? _peer;
  AgentSession? _session;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _noVideo;

  /// Görüntü sürerken bu sağlayıcıyı ve cihaz bağlantısını açık tutar.
  ProviderSubscription<CameraViewState>? _hold;

  /// Başlatma denemesinin kuşağı; durdurma ve kopma süren denemeyi geçersiz kılar.
  var _gen = 0;

  CameraPeer? get peer => _peer;

  /// Sanal kamerada gösterilen iz.
  String? _sharedTrack;
  VirtualCamera? _virtual;
  _SharedOwner? _owner;

  /// Yerini başka telefon aldı; o kapanınca bu yeniden gösterilir.
  var _replaced = false;

  @override
  CameraViewState build() {
    ref.listen(agentSessionProvider(deviceId), (_, _) {});
    ref.listen(linkStatusProvider(deviceId), (_, next) {
      if (next.reconnecting && state.active) {
        unawaited(_finish('connection', remote: false));
      }
    });
    ref.listen(
      appPrefsProvider.select((p) => p.cameraEverywhere),
      (_, on) => unawaited(on ? _share() : _unshare()),
    );
    ref.listen(_sharedOwnerProvider, (_, owner) {
      if (owner == null) {
        if (_replaced && ref.read(appPrefsProvider).cameraEverywhere) {
          unawaited(_share());
        }
      } else if (owner != deviceId && _sharedTrack != null) {
        _sharedTrack = null;
        _replaced = true;
        state = state.copyWith(shared: SharedCamera.off);
      }
    });
    ref.onDispose(() => unawaited(_teardown(remote: true)));
    return const CameraViewState();
  }

  Future<void> start() async {
    if (state.active) return;
    final gen = ++_gen;
    bool stale() => !ref.mounted || gen != _gen;
    state = const CameraViewState(phase: CameraViewPhase.connecting);
    _hold = ref.container.listen(cameraSessionProvider(deviceId), (_, _) {});
    try {
      final s = await ref.read(agentSessionProvider(deviceId).future);
      if (stale()) return;
      _session = s;
      _subs.add(s.cameraEvents.listen(_onEvent));
      final offer = await s.cameraStart();
      if (stale()) {
        // Beklerken vazgeçildi: telefondaki kamera açık kalmasın.
        unawaited(s.cameraStop().catchError((Object _) {}));
        return;
      }
      final peer = _peer = ref.read(cameraPeerFactoryProvider)();
      _subs
        ..add(peer.state.listen(_onPeer))
        ..add(peer.stats.listen(_onStats));
      state = state.copyWith(settings: offer.settings);
      final answer = await peer.answer(offer.sdp);
      if (stale()) return;
      await s.cameraAnswer(answer);
    } catch (e) {
      if (stale()) return;
      _gen++;
      state = CameraViewState(phase: CameraViewPhase.error, error: e);
      await _teardown(remote: true);
    }
  }

  void _onStats(ScreenStats s) {
    if (!ref.mounted || !state.active) return;
    if (s.fps > 0) _noVideo?.cancel();
    state = state.copyWith(stats: s, noVideo: s.fps > 0 ? false : null);
  }

  void _onPeer(PeerState p) {
    if (!ref.mounted || !state.active) return;
    switch (p) {
      case PeerState.connected:
        if (state.phase == CameraViewPhase.live) return;
        state = state.copyWith(phase: CameraViewPhase.live);
        if (ref.read(appPrefsProvider).cameraEverywhere) unawaited(_share());
        _noVideo = Timer(kCameraNoVideoAfter, () {
          if (ref.mounted && state.phase == CameraViewPhase.live) {
            state = state.copyWith(noVideo: true);
          }
        });
      case PeerState.failed || PeerState.closed:
        unawaited(_finish('ice', remote: true));
      case PeerState.connecting || PeerState.disconnected:
        break;
    }
  }

  /// Görüntüyü sanal kamerada gösterir; açılamaması uygulamadaki görüntüyü etkilemez.
  Future<void> _share() async {
    final camera = ref.read(virtualCameraProvider);
    final track = _peer?.videoTrackId;
    if (camera == null ||
        track == null ||
        _sharedTrack == track ||
        state.phase != CameraViewPhase.live) {
      return;
    }
    _virtual = camera;
    _sharedTrack = track;
    _replaced = false;
    final owner = ref.read(_sharedOwnerProvider.notifier);
    _owner = owner;
    bool stale() => !ref.mounted || _sharedTrack != track;
    state = state.copyWith(shared: SharedCamera.starting);
    try {
      final s = await camera.support();
      if (stale()) return;
      if (!s.supported || !s.installed) {
        _sharedTrack = null;
        state = state.copyWith(shared: SharedCamera.off);
        return;
      }
      owner.take(deviceId);
      await camera.start(track);
      if (!stale()) state = state.copyWith(shared: SharedCamera.on);
    } catch (e) {
      if (stale()) return;
      _sharedTrack = null;
      state = state.copyWith(
        shared: e is VirtualCameraException && e.denied
            ? SharedCamera.denied
            : SharedCamera.failed,
      );
      owner.release(deviceId);
    }
  }

  Future<void> _unshare() async {
    final track = _sharedTrack;
    _sharedTrack = null;
    _replaced = false;
    if (ref.mounted && state.shared != SharedCamera.off) {
      state = state.copyWith(shared: SharedCamera.off);
    }
    if (track == null) return;
    try {
      await _virtual?.stop(track);
    } catch (_) {} // kamera zaten kapanmış olabilir
    // Bu arada yeniden gösterilmeye başladıysa sahipliği sürer.
    if (_sharedTrack == null) _owner?.release(deviceId);
  }

  void _onEvent(CameraEvent e) {
    if (!ref.mounted || !state.active) return;
    switch (e) {
      case CameraStopped(:final reason):
        unawaited(_finish(reason, remote: false));
      case CameraChanged(:final settings):
        state = state.copyWith(settings: settings);
    }
  }

  /// Süren görüntünün ayarını değiştirir; hata çağırana ulaşır.
  Future<void> configure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) async {
    final s = _session;
    if (s == null || !state.active) return;
    final next = await s.cameraConfigure(
      facing: facing,
      resolution: resolution,
      rotation: rotation,
    );
    if (ref.mounted && state.active) state = state.copyWith(settings: next);
  }

  /// Görüntüyü ve telefondaki kamerayı kapatır.
  Future<void> stop() => _finish('client', remote: true);

  Future<void> _finish(String reason, {required bool remote}) async {
    if (!ref.mounted || !state.active) return;
    _gen++;
    state = CameraViewState(phase: CameraViewPhase.stopped, stopReason: reason);
    await _teardown(remote: remote);
  }

  Future<void> _teardown({required bool remote}) async {
    _noVideo?.cancel();
    final peer = _peer;
    final session = _session;
    // Kapanış sürerken yeniden başlatılırsa yenisininki kapatılmasın.
    final hold = _hold;
    _hold = null;
    _peer = null;
    _session = null;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    // Sanal kamera izi bırakmadan bağlantı kapanmaz.
    await _unshare();
    try {
      if (remote) await session?.cameraStop();
    } catch (_) {
      // zaten kapanmış olabilir
    }
    await peer?.close();
    hold?.close();
  }
}

final cameraSessionProvider = NotifierProvider.autoDispose
    .family<CameraSessionNotifier, CameraViewState, String>(
      CameraSessionNotifier.new,
    );
