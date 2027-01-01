import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../state/agent_session.dart';
import '../state/panel_providers.dart';
import '../state/reconnect.dart';
import '../state/transfers.dart';
import '../state/view_cache.dart' show safeLocalName;
import 'input/input_event.dart';
import 'last_frame.dart';
import 'screen_peer.dart';
import 'screen_recorder.dart';

/// Yayının evresi. [interrupted]: bağlantı koptu, yeniden bağlanınca yayın kendiliğinden
/// yeniden başlatılacak (ADR-0034 §4).
enum ScreenPhase { idle, connecting, live, interrupted, stopped, error }

/// Yerel durdurma nedeni: uygulama arka plana geçti.
const kStopPaused = 'paused';

/// Bekleyen yönetici onayı isteği.
class ElevationNeed {
  const ElevationNeed(this.reason, this.method);
  final ElevationReason reason;
  final ElevationMethod method;
}

class ScreenViewState {
  const ScreenViewState({
    this.phase = ScreenPhase.idle,
    this.monitor = 0,
    this.quality = ScreenQuality.medium,
    this.offer,
    this.stats,
    this.elevation,
    this.secure = false,
    this.approved = false,
    this.stopReason,
    this.error,
    this.consentPending = false,
    this.consentAuto = false,
    this.resumed = false,
    this.noVideo = false,
    this.recordingSince,
  });

  final ScreenPhase phase;
  final int monitor;
  final ScreenQuality quality;
  final ScreenOffer? offer;
  final ScreenStats? stats;

  /// Ajan onay istedi ve henüz verilmedi.
  final ElevationNeed? elevation;

  /// Giriş masaüstü güvenli (UAC, kilit ekranı); onaysızken görüntü gelmez.
  final bool secure;
  final bool approved;
  final String? stopReason;
  final Object? error;

  /// Android: telefonda ekran kaydı onayı bekleniyor (teklif gelince kalkar).
  final bool consentPending;

  /// Android: otomatik onay deneniyor (ADR-0031).
  final bool consentAuto;

  /// Yayın kopmadan sonra kendiliğinden yeniden başlatıldı; hata olursa "Yayın kesildi"
  /// ve "Yeniden başlat" gösterilir.
  final bool resumed;

  /// Bağlantı kuruldu ama [kScreenNoVideoAfter] içinde hiç kare gelmedi.
  final bool noVideo;

  /// Kaydın başladığı an; null: kayıt yok (ADR-0096).
  final DateTime? recordingSince;

  ScreenViewState copyWith({
    ScreenPhase? phase,
    int? monitor,
    ScreenQuality? quality,
    ScreenOffer? offer,
    ScreenStats? stats,
    ElevationNeed? Function()? elevation,
    bool? secure,
    bool? approved,
    String? stopReason,
    Object? error,
    bool? consentPending,
    bool? consentAuto,
    bool? resumed,
    bool? noVideo,
    DateTime? Function()? recordingSince,
  }) => ScreenViewState(
    phase: phase ?? this.phase,
    monitor: monitor ?? this.monitor,
    quality: quality ?? this.quality,
    offer: offer ?? this.offer,
    stats: stats ?? this.stats,
    elevation: elevation == null ? this.elevation : elevation(),
    secure: secure ?? this.secure,
    approved: approved ?? this.approved,
    stopReason: stopReason ?? this.stopReason,
    error: error ?? this.error,
    consentPending: consentPending ?? this.consentPending,
    consentAuto: consentAuto ?? this.consentAuto,
    resumed: resumed ?? this.resumed,
    noVideo: noVideo ?? this.noVideo,
    recordingSince: recordingSince == null
        ? this.recordingSince
        : recordingSince(),
  );
}

/// Bir cihazın ekran yayını: sinyalleşme (WebSocket) + WebRTC eşi.
/// Kopma sonrası yeniden başlatmada `busy` için yeniden deneme aralığı ve süresi.
const kScreenBusyRetry = Duration(seconds: 2);
const kScreenBusyRetryFor = Duration(seconds: 20);

/// Canlı yayında ilk kare bu sürede gelmezse kullanıcıya söylenir.
const kScreenNoVideoAfter = Duration(seconds: 8);

/// Kayıt durdurulunca yoldaki karelerin beklendiği süre.
const kRecordDrain = Duration(seconds: 2);

class ScreenSessionNotifier extends Notifier<ScreenViewState> {
  ScreenSessionNotifier(this.deviceId);
  final String deviceId;

  ScreenPeer? _peer;
  final _subs = <StreamSubscription<Object?>>[];
  AgentSession? _session;
  var _hideIndicator = false;
  Timer? _noVideo;

  late LastFramesNotifier _frames;
  var _fps = 0;

  /// Bu yayında yönetici penceresi ya da güvenli ekran görünmüş olabilir: kare alınmaz.
  var _private = false;

  /// Başlatma denemesinin kuşağı: kopma süren denemeyi geçersiz kılar; onun geç
  /// gelen sonucu (çoğunlukla kapanma hatası) askıdaki ya da yeni denemeyi ezmez.
  var _gen = 0;

  /// Canlı eş (video görünümü için).
  ScreenPeer? get peer => _peer;

  @override
  ScreenViewState build() {
    _frames = ref.read(lastFramesProvider.notifier);
    listenSelf((_, s) {
      _fps = s.stats?.fps ?? 0;
      _private = s.secure || s.approved || s.elevation != null || _private;
    });
    ref.onDispose(() => unawaited(_teardown(remote: true)));
    ref.listen(linkStatusProvider(deviceId), _onLink);
    return const ScreenViewState();
  }

  /// Bağlantı kopunca yayın askıya alınır (ajan kopan sahibin yayınını zaten kapatır);
  /// yeniden bağlanınca bir kez aynı monitör ve kaliteyle başlatılır. Yönetici onayı
  /// taşınmaz: gerekirse ajan yeniden ister (ADR-0034 §4).
  void _onLink(LinkStatus? prev, LinkStatus next) {
    if (!ref.mounted) return;
    final p = state.phase;
    if (next.reconnecting) {
      if (p == ScreenPhase.connecting || p == ScreenPhase.live) {
        _gen++;
        state = state.copyWith(phase: ScreenPhase.interrupted);
        unawaited(_teardown(remote: false));
      }
    } else if (p == ScreenPhase.interrupted) {
      unawaited(
        start(
          monitor: state.monitor,
          quality: state.quality,
          hideIndicator: _hideIndicator,
          resumed: true,
        ),
      );
    }
  }

  /// [hideIndicator]: "yönetici olarak bağlan" (ADR-0029). [resumed]: kopmadan sonra
  /// yeniden başlatma (kendiliğinden ya da "Yeniden başlat").
  Future<void> start({
    int monitor = 0,
    ScreenQuality quality = ScreenQuality.medium,
    bool hideIndicator = false,
    bool resumed = false,
  }) async {
    if (state.phase == ScreenPhase.connecting ||
        state.phase == ScreenPhase.live) {
      return;
    }
    _hideIndicator = hideIndicator;
    _private = false;
    final gen = ++_gen;
    bool stale() => !ref.mounted || gen != _gen;
    state = ScreenViewState(
      phase: ScreenPhase.connecting,
      monitor: monitor,
      quality: quality,
      resumed: resumed,
    );
    try {
      final s = await ref.read(agentSessionProvider(deviceId).future);
      if (stale()) return;
      _session = s;
      _subs.add(s.screenEvents.listen(_onEvent));
      if (s.info.platform != 'android') {
        // Süresi dolunca yayın sürer, yönetici denetimi kapanır (ADR-0063).
        _subs.add(
          s.elevation.changes.listen((e) {
            if (ref.mounted && !e.active && state.approved) {
              state = state.copyWith(approved: false);
            }
          }, onError: (Object _) {}),
        );
      }
      final offer = await _startWithRetry(
        s,
        monitor: monitor,
        quality: quality,
        hideIndicator: hideIndicator,
        resumed: resumed,
        stale: stale,
      );
      if (offer == null) return; // beklerken geçersiz oldu
      if (stale()) {
        // Görünümden çıkıldı ya da bağlantı koptu: ajanın kurduğu yayın sahipsiz kalmasın.
        unawaited(s.screenStop().catchError((Object _) {}));
        return;
      }
      final peer = _peer = ref.read(screenPeerFactoryProvider)();
      _subs
        ..add(peer.state.listen(_onPeerState))
        ..add(
          peer.stats.listen((st) {
            if (!ref.mounted) return;
            if (st.fps > 0) _noVideo?.cancel();
            state = state.copyWith(
              stats: st,
              noVideo: st.fps > 0 ? false : null,
            );
          }),
        );
      state = state.copyWith(offer: offer, consentPending: false);
      final answer = await peer.answer(offer.sdp);
      if (stale() || _peer != peer) return;
      await s.screenAnswer(answer);
    } catch (e) {
      if (stale()) return;
      await _teardown(remote: true);
      state = state.copyWith(phase: ScreenPhase.error, error: e);
    }
  }

  /// Kopmadan sonra yeniden başlatmada ajan eski bağlantının yayınını henüz kapatmamış
  /// olabilir (eski bağlantı ajanda yarı açık; ICE zaman aşımı ~10 sn): `busy` gelirse
  /// [kScreenBusyRetry] arayla en çok [kScreenBusyRetryFor] boyunca yeniden denenir.
  /// Deneme geçersiz olursa (kopma, durdurma, görünümden çıkış) null.
  Future<ScreenOffer?> _startWithRetry(
    AgentSession s, {
    required int monitor,
    required ScreenQuality quality,
    required bool hideIndicator,
    required bool resumed,
    required bool Function() stale,
  }) async {
    var waited = Duration.zero;
    while (true) {
      try {
        return await s.screenStart(
          monitor: monitor,
          quality: quality,
          hideIndicator: hideIndicator,
        );
      } on RcRemoteException catch (e) {
        final retry =
            resumed &&
            e.reason == 'busy' &&
            waited + kScreenBusyRetry <= kScreenBusyRetryFor;
        if (!retry) rethrow;
      }
      await Future<void>.delayed(kScreenBusyRetry);
      waited += kScreenBusyRetry;
      if (stale()) return null;
    }
  }

  void _onPeerState(PeerState p) {
    if (!ref.mounted) return;
    switch (p) {
      case PeerState.connected:
        if (state.phase == ScreenPhase.connecting) {
          state = state.copyWith(phase: ScreenPhase.live);
          _noVideo?.cancel();
          _noVideo = Timer(kScreenNoVideoAfter, () {
            if (ref.mounted && state.phase == ScreenPhase.live) {
              state = state.copyWith(noVideo: true);
            }
          });
        }
      case PeerState.failed || PeerState.closed:
        if (state.phase == ScreenPhase.connecting ||
            state.phase == ScreenPhase.live) {
          unawaited(_finish('ice', remote: true));
        }
      case PeerState.connecting || PeerState.disconnected:
        break;
    }
  }

  void _onEvent(ScreenEvent e) {
    if (!ref.mounted) return;
    switch (e) {
      case ScreenStopped(:final reason):
        unawaited(_finish(reason, remote: false));
      case final ScreenCursor c:
        pcCursor.value = c;
      case ScreenDesktopChanged(:final secure):
        state = state.copyWith(secure: secure);
      case ScreenElevationRequired(:final reason, :final method):
        if (!state.approved) {
          state = state.copyWith(
            elevation: () => ElevationNeed(reason, method),
            secure: reason == ElevationReason.secureDesktop
                ? true
                : state.secure,
          );
        }
      case ScreenElevated():
        state = state.copyWith(approved: true, elevation: () => null);
      case ScreenConsentPending(:final auto):
        if (state.phase == ScreenPhase.connecting && state.offer == null) {
          state = state.copyWith(consentPending: true, consentAuto: auto);
        }
      case ScreenResized(:final width, :final height):
        // Android döndü: görüntü ve giriş eşlemesi yeni boyutla.
        final o = state.offer;
        if (o != null) {
          state = state.copyWith(
            offer: ScreenOffer(
              sdp: o.sdp,
              encoder: o.encoder,
              width: width,
              height: height,
              fps: o.fps,
            ),
          );
        }
    }
  }

  /// Kesilen yayını aynı monitör ve kaliteyle yeniden başlatır ("Yeniden başlat").
  Future<void> restart() => start(
    monitor: state.monitor,
    quality: state.quality,
    hideIndicator: _hideIndicator,
    resumed: true,
  );

  ScreenRecorder? _recorder;
  StreamSubscription<Uint8List?>? _recordSub;

  /// Kaydı başlatır. İzlenen cihaz önce "kaydediliyor" yazısını gösterir; gösteremezse hata
  /// fırlatılır ve kayıt olmaz. Dönen kaydın `done`'ı, kayıt neden biterse bitsin gelir.
  /// [name]: uzantısız dosya adı.
  Future<ScreenRecorder?> startRecording(String name) async {
    final peer = _peer, s = _session;
    if (peer == null ||
        s == null ||
        _recorder != null ||
        state.phase != ScreenPhase.live) {
      return null;
    }
    final r = _recorder = ScreenRecorder(
      ref.read(downloadSinkProvider),
      deviceId,
      safeLocalName(name),
      onFailed: () => unawaited(stopRecording()),
    );
    // Kanal yanıttan önce açılabilir: önce dinlenir.
    _recordSub = peer.recording.listen((m) {
      m == null ? _endRecording() : r.add(m);
    });
    try {
      await s.screenRecord(true);
    } catch (_) {
      if (_recorder == r) _endRecording();
      rethrow;
    }
    if (ref.mounted && _recorder == r) {
      state = state.copyWith(recordingSince: DateTime.now);
    }
    return r;
  }

  /// Ajan kanalı kapatınca (bekleyen kareler geldikten sonra) dosya biter.
  Future<void> stopRecording() async {
    final r = _recorder;
    if (r == null) return;
    try {
      await _session?.screenRecord(false);
      await r.done.timeout(kRecordDrain);
    } catch (_) {
      // yayın durmuş ya da kanal kapanmamış olabilir: eldeki kadarı kaydedilir
    }
    if (_recorder == r) _endRecording();
  }

  void _endRecording() {
    final r = _recorder;
    if (r == null) return;
    _recorder = null;
    unawaited(_recordSub?.cancel());
    _recordSub = null;
    unawaited(r.finish());
    if (ref.mounted) state = state.copyWith(recordingSince: () => null);
  }

  /// Bilgisayarın imlecinin son bildirilen yeri (ADR-0115). Saniyede 20 kez değişebildiği için
  /// [ScreenViewState]'te değildir.
  final pcCursor = ValueNotifier<ScreenCursor?>(null);

  /// İmlecin yerini ister ya da bırakır. false: bilgisayar bunu bilmiyor.
  Future<bool> watchCursor(bool on) async {
    try {
      await _session?.screenCursor(on);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Giriş olayını PC'ye gönderir.
  void send(InputEvent e) => _peer?.send(e);

  Future<void> configure({int? monitor, ScreenQuality? quality}) async {
    final s = _session;
    if (s == null) return;
    await s.screenConfigure(monitor: monitor, quality: quality);
    if (ref.mounted) {
      state = state.copyWith(monitor: monitor, quality: quality);
    }
  }

  /// Yönetici kontrolünü onaylatır; hata (`bad_password`, `locked_out`, `rejected`,
  /// `timeout`…) çağırana fırlatılır.
  Future<void> elevate({String? password}) async {
    final s = _session;
    if (s == null) throw const RcConnectionClosedException();
    await s.screenElevate(password: password);
  }

  /// Onay penceresi kapatıldı; istek kalkar (bant gösterilir).
  void dismissElevation() {
    if (ref.mounted) state = state.copyWith(elevation: () => null);
  }

  /// Basılı tuşları bırakır ve yayını durdurur.
  Future<void> stop([String reason = 'client']) =>
      _finish(reason, remote: true);

  Future<void> _finish(String reason, {required bool remote}) async {
    if (state.phase == ScreenPhase.stopped) return;
    _gen++; // süren başlatma denemesi artık geçersiz
    if (ref.mounted) {
      state = state.copyWith(phase: ScreenPhase.stopped, stopReason: reason);
    }
    // Kopan ya da arka plana geçen yayında kare beklenmez.
    if (reason != 'client') _fps = 0;
    await _teardown(remote: remote);
  }

  /// Kullanıcının kapattığı yayının son karesini saklar. Görüntü akmıyorsa beklenmez.
  Future<void> _keepFrame(ScreenPeer peer) async {
    if (_private || _fps == 0) return;
    try {
      await null; // kapanan sağlayıcının içinden başka sağlayıcı okunamaz
      if (!_frames.enabled) return;
      final bytes = await peer.captureFrame();
      if (bytes != null && !_private) await _frames.put(deviceId, bytes);
    } catch (_) {} // uygulama kapanıyor
  }

  Future<void> _teardown({required bool remote}) async {
    _noVideo?.cancel();
    _endRecording();
    if (_peer == null && _subs.isEmpty) return; // zaten kapalı
    final peer = _peer;
    _peer = null;
    peer?.send(const InputReleaseAll());
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    if (remote && peer != null) await _keepFrame(peer);
    if (remote) {
      try {
        await _session?.screenStop();
      } catch (_) {} // yayın zaten durmuş olabilir
    }
    await peer?.close();
  }
}

final screenSessionProvider = NotifierProvider.autoDispose
    .family<ScreenSessionNotifier, ScreenViewState, String>(
      ScreenSessionNotifier.new,
    );

/// Monitör listesi (Ekran sekmesi).
final screenMonitorsProvider = FutureProvider.autoDispose
    .family<List<MonitorInfo>, String>((ref, deviceId) async {
      final s = await ref.watch(agentSessionProvider(deviceId).future);
      return s.screenMonitors();
    }, retry: (_, _) => null);
