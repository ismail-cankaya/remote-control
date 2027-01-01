import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screen/screen_peer.dart' show PeerState;
import '../screens/this_device/admin_gateway.dart';
import '../state/agent_session.dart';
import '../state/app_prefs.dart';
import '../state/panel_providers.dart';
import 'support_peer.dart';

/// Süren ya da az önce biten görüşme (ADR-0067).
@immutable
class SupportCall {
  const SupportCall({
    this.deviceId,
    required this.name,
    required this.media,
    this.state = SupportState.asking,
    this.since,
    this.startsIn,
    this.ended,
    this.declined = const {},
    this.failed = const {},
    this.adding = const {},
    this.addingIn,
    this.peer,
  });

  /// Görüşülen bilgisayar; görüşme bu bilgisayardaysa null.
  final String? deviceId;

  /// Karşıdaki cihazın adı.
  final String name;

  /// Açık ortamlar; kapatılan çıkar.
  final Set<SupportMedium> media;
  final SupportState state;

  /// Bağlandığı an.
  final DateTime? since;

  /// Sorulmadan başlıyor: ortamlar bu kadar saniye sonra açılır.
  final int? startsIn;

  /// Bittiyse nedeni.
  final SupportEnd? ended;

  /// İstenip bilgisayarda kabul edilmeyenler.
  final Set<SupportMedium> declined;

  /// Açılamadığı için kapananlar.
  final Set<SupportMedium> failed;

  /// Bilgisayarda kabulü beklenen yeni ortamlar.
  final Set<SupportMedium> adding;

  /// Yeni ortamlar sorulmadan, bu kadar saniye sonra açılacak.
  final int? addingIn;

  /// Görüntülerin kaynağı; bağlantı kurulurken doludur, görüşme bitince null.
  final SupportPeer? peer;

  bool get live => ended == null;

  SupportCall copyWith({
    Set<SupportMedium>? media,
    SupportState? state,
    DateTime? since,
    int? startsIn,
    SupportEnd? ended,
    Set<SupportMedium>? declined,
    Set<SupportMedium>? failed,
    Set<SupportMedium>? adding,
    int? addingIn,
    SupportPeer? peer,
  }) => SupportCall(
    deviceId: deviceId,
    name: name,
    media: media ?? this.media,
    state: state ?? this.state,
    since: since ?? this.since,
    startsIn: state == null ? this.startsIn : startsIn,
    ended: ended ?? this.ended,
    declined: declined ?? this.declined,
    failed: failed ?? this.failed,
    adding: adding ?? this.adding,
    addingIn: adding == null ? addingIn ?? this.addingIn : null,
    peer: (ended ?? this.ended) == null ? peer ?? this.peer : null,
  );
}

/// Görüşmenin telefonda gerektirdiği izinlerin sonucu.
enum SupportPermit {
  granted,
  micDenied,
  cameraDenied,

  /// Kamera şu an bilgisayara görüntü gönderiyor (ADR-0061); aynı anda tek kullanan olur.
  cameraBusy,
}

/// Telefonun görüşme için yapması gerekenler: izinler ve sürekli bildirim. Bilgisayarda yoktur
/// (null).
abstract class SupportHost {
  /// Gerekli izinler; yoksa sorar.
  Future<SupportPermit> permit({required bool mic, required bool camera});

  /// Sürekli bildirimi gösterir. [mic] ve [camera]: telefonunki açılacak; [video]: ekranda
  /// görüntü var, ekran kapanmasın. Ortamlar değişince yeniden çağrılır; ortam eklenirken
  /// uygulama öndedir.
  Future<void> start({
    required String name,
    required bool mic,
    required bool camera,
    required bool video,
  });
  Future<void> stop();

  /// Bildirimdeki "Bitir".
  Stream<void> get endRequests;
}

final supportHostProvider = Provider<SupportHost?>((_) => null);

/// İzin verilmedi ya da kamera kullanımda.
class SupportPermitException implements Exception {
  const SupportPermitException(this.permit);
  final SupportPermit permit;
}

/// Bağlantı bu kadar kopuk kalırsa görüşme biter.
const kSupportLost = Duration(seconds: 10);

/// Bir ucun ses bağlantısı ve kopuş izlemesi.
class _Line {
  _Line(
    this.peer, {
    required this.up,
    required this.down,
    required void Function(SupportMedium) failed,
  }) {
    _fails = peer.failures.listen(failed);
    _sub = peer.state.listen((s) {
      _lost?.cancel();
      switch (s) {
        case PeerState.connected:
          up();
        case PeerState.disconnected:
          _lost = Timer(kSupportLost, down);
        case PeerState.failed || PeerState.closed:
          down();
        case PeerState.connecting:
      }
    });
  }
  final SupportPeer peer;
  final void Function() up;
  final void Function() down;
  late final StreamSubscription<PeerState> _sub;
  late final StreamSubscription<SupportMedium> _fails;
  Timer? _lost;

  Future<void> close() async {
    _lost?.cancel();
    unawaited(_sub.cancel());
    unawaited(_fails.cancel());
    await peer.close();
  }
}

/// Kumandanın görüşmesi. Aynı anda tek görüşme vardır; sayfadan çıkılsa da sürer.
class SupportCallNotifier extends Notifier<SupportCall?> {
  SupportAdminApi? _api;
  String? _id;
  _Line? _line;
  SupportHost? _host;
  final _open = <void Function()>[];
  var _run = 0;

  /// Önceki görüşmenin mikrofonu ve bildirimi kapanana dek sürer.
  Future<void> _closing = Future.value();

  @override
  SupportCall? build() {
    ref.onDispose(() => _release());
    return null;
  }

  void _release() {
    _run++;
    for (final f in _open) {
      f();
    }
    _open.clear();
    final line = _line, host = _host;
    _line = _host = _api = null;
    _noticed = null;
    _id = null;
    final before = _closing;
    _closing = () async {
      await before;
      await line?.close();
      try {
        await host?.stop(); // bildirim mikrofondan önce kalkmasın
      } catch (_) {}
    }();
  }

  /// Görüşme ister. Eski ya da sıkı moddaki bilgisayarda Yönetici Modu yoksa ya da bilgisayar kabul edecek durumda değilse hata
  /// verir; sonrası [state]'ten izlenir.
  Future<void> start(
    String deviceId,
    String name,
    Set<SupportMedium> media,
  ) async {
    if (state?.live == true) return;
    final c = ref.container;
    final host = ref.read(supportHostProvider);
    if (host != null) {
      final p = await host.permit(
        mic: media.contains(SupportMedium.adminMic),
        camera: media.contains(SupportMedium.adminCam),
      );
      if (p != SupportPermit.granted) throw SupportPermitException(p);
    }
    if (!ref.mounted || state?.live == true) return;
    _release();
    final run = _run;
    await _closing;
    if (run != _run || !ref.mounted) return;
    // Sayfa kapansa da bağlantı görüşme boyunca açık kalır.
    final hold = c.listen(agentSessionProvider(deviceId), (_, _) {});
    _open.add(hold.close);
    state = SupportCall(deviceId: deviceId, name: name, media: {...media});
    try {
      final AgentSession s = await c.read(
        agentSessionProvider(deviceId).future,
      );
      if (run != _run) return;
      final api = _api = s.support;
      final early = <SupportEvent>[]; // yanıttan önce gelen olay
      final sub = api.events.listen(
        (e) => _id == null ? early.add(e) : _onEvent(e, run),
        onError: (Object _) {},
        onDone: () => _end(SupportEnd.connection, run),
      );
      _open.add(() => unawaited(sub.cancel()));
      final id = await api.request(media);
      if (run != _run) {
        unawaited(api.end(id).catchError((Object _) {})); // bu arada vazgeçildi
        return;
      }
      _id = id;
      for (final e in early) {
        _onEvent(e, run);
      }
      if (host == null || run != _run) return;
      _host = host;
      final ends = host.endRequests.listen((_) => unawaited(end()));
      _open.add(() => unawaited(ends.cancel()));
      await _notice(host, name, state!.media);
      if (run != _run) await host.stop(); // başlarken bitti
    } catch (_) {
      if (run == _run) {
        if ((_api, _id) case (final api?, final id?)) {
          unawaited(api.end(id).catchError((Object _) {}));
        }
        _release();
        if (ref.mounted) state = null;
      }
      rethrow;
    }
  }

  /// Bildirimin son bildirilen hâli. Değişmediyse yeniden istenmez: Android arkadaki uygulamanın
  /// kamera ve mikrofon bildirimini reddedebilir.
  (bool, bool, bool)? _noticed;

  Future<void> _notice(
    SupportHost host,
    String name,
    Set<SupportMedium> media,
  ) async {
    final want = (
      media.contains(SupportMedium.adminMic),
      media.contains(SupportMedium.adminCam),
      media.any((m) => m.video),
    );
    if (want == _noticed) return;
    _noticed = null;
    final run = _run;
    await host.start(name: name, mic: want.$1, camera: want.$2, video: want.$3);
    if (run == _run) _noticed = want;
  }

  /// Ortamlar değişti: kapananlar önce bırakılır, bildirim sonra değişir.
  Future<void> _narrowed(Set<SupportMedium> media, int run) async {
    await _line?.peer.keepOnly(media);
    final host = _host, now = state;
    if (host == null || now == null || run != _run) return;
    try {
      await _notice(host, now.name, {...media, ...now.adding});
    } catch (_) {}
  }

  /// Süren görüşmeye ortam eklemek ister; bilgisayarda yeniden sorulur ya da geri sayımdan sonra eklenir. Telefonda
  /// izin verilmediyse hata verir. Ret [SupportCall.declined] ile bildirilir, görüşme sürer.
  Future<void> add(Set<SupportMedium> media) async {
    final api = _api, id = _id, run = _run;
    bool ready() =>
        run == _run &&
        state?.state == SupportState.active &&
        state!.adding.isEmpty;
    if (api == null || id == null || !ready()) return;
    final host = _host;
    if (host != null) {
      final p = await host.permit(
        mic: media.contains(SupportMedium.adminMic),
        camera: media.contains(SupportMedium.adminCam),
      );
      if (p != SupportPermit.granted) throw SupportPermitException(p);
    }
    if (!ready()) return;
    final now = state!;
    state = now.copyWith(
      adding: media,
      declined: now.declined.difference(media),
      failed: now.failed.difference(media),
    );
    try {
      // Android mikrofon ve kamera bildirimini yalnız uygulama öndeyken kabul eder; yanıt gelene
      // dek uygulama arkaya gidebilir.
      if (host != null) {
        await _notice(host, now.name, {...now.media, ...media});
      }
      if (run != _run) return;
      final soon = await api.add(id, media);
      if (soon != null && run == _run && state!.adding.isNotEmpty) {
        state = state!.copyWith(addingIn: soon);
      }
    } catch (_) {
      if (run == _run) {
        state = state?.copyWith(adding: const {});
        unawaited(_narrowed(state!.media, run));
      }
      rethrow;
    }
  }

  void _onEvent(SupportEvent e, int run) {
    final now = state;
    if (run != _run || now == null || e.callId != _id) return;
    switch (e) {
      case SupportStateChanged(state: final s, :final media, :final startsIn):
        final lost = now.state == SupportState.asking
            ? now.media.difference(media)
            : null;
        state = now.copyWith(
          state: s,
          media: media,
          since: s == SupportState.active ? DateTime.now() : null,
          startsIn: startsIn,
          declined: lost,
        );
        if (lost != null && lost.isNotEmpty) unawaited(_narrowed(media, run));
      case SupportMediaChanged(:final media, :final failed, :final added):
        final done = added.isNotEmpty;
        state = now.copyWith(
          media: media,
          failed: {...now.failed, ?failed},
          declined: done
              ? {...now.declined, ...now.adding.difference(added)}
              : null,
          adding: done ? const {} : null,
        );
        unawaited(_narrowed(media, run));
      case SupportAddDeclined():
        state = now.copyWith(
          declined: {...now.declined, ...now.adding},
          adding: const {},
        );
        unawaited(_narrowed(now.media, run));
      case SupportSdp(:final sdp):
        unawaited(_answer(sdp, now.media, run));
      case SupportEnded(:final reason):
        _end(reason, run);
    }
  }

  Future<void> _answer(String sdp, Set<SupportMedium> media, int run) async {
    final api = _api!, id = _id!;
    final line = _line ??= _Line(
      ref.read(supportPeerFactoryProvider)(),
      up: () {},
      down: () => _fail(SupportEnd.connectFailed, run),
      failed: (m) => _failed(api, id, m, run),
    );
    state = state?.copyWith(peer: line.peer);
    try {
      final answer = await line.peer.answer(sdp, media);
      if (run != _run) return;
      final open = state!.media; // bu arada kapatılan ortam açılmasın
      if (!setEquals(open, media)) await line.peer.keepOnly(open);
      await api.answer(id, answer);
    } catch (_) {
      _fail(SupportEnd.connectFailed, run);
    }
  }

  /// Bu telefonda açılamayan ortam; sonuncusuysa görüşmeyi servis bitirir.
  void _failed(SupportAdminApi api, String id, SupportMedium m, int run) {
    if (run != _run) return;
    unawaited(api.close(id, m, failed: true).catchError((Object _) {}));
  }

  /// Bu uçtaki hata: karşıya haber verilir, neden burada olandır.
  void _fail(SupportEnd reason, int run) {
    if (run != _run) return;
    final api = _api, id = _id;
    if (api != null && id != null) {
      unawaited(api.end(id).catchError((Object _) {}));
    }
    _end(reason, run);
  }

  void _end(SupportEnd reason, int run) {
    if (run != _run || !ref.mounted) return;
    _release();
    state = state?.copyWith(ended: reason);
  }

  /// Görüşmeyi ya da bekleyen isteği bitirir.
  Future<void> end() async => _fail(SupportEnd.adminEnded, _run);

  Future<void> close(SupportMedium m) async {
    final api = _api, id = _id;
    if (api == null || id == null) return;
    // Bu telefonun mikrofonu ve kamerası karşının yanıtını beklemez.
    if (m == SupportMedium.adminMic || m == SupportMedium.adminCam) {
      await _line?.peer.keepOnly({...state!.media}..remove(m));
    }
    await api.close(id, m);
  }

  /// Biten görüşmenin özetini kaldırır.
  void clear() {
    if (state?.live == false) state = null;
  }
}

final supportCallProvider = NotifierProvider<SupportCallNotifier, SupportCall?>(
  SupportCallNotifier.new,
);

/// Bilgisayardaki görüşme. Mikrofon ve kamera yalnız servisin biletiyle, servisin verdiği listeye göre
/// açılır; servise bağlantı kopunca hemen kapanır.
class PcSupportCallNotifier extends Notifier<SupportCall?> {
  /// Yeni açılan uygulamanın servise bağlanması için beklenen süre.
  static const gatewayWait = Duration(seconds: 20);

  SupportPcApi? _api;
  String? _id;
  _Line? _line;

  /// Teklif gönderildi, cevabı bekleniyor; bu sırada eklenen ortam sonraki teklife kalır.
  var _offering = false, _again = false;
  final _open = <void Function()>[];
  var _run = 0;

  @override
  SupportCall? build() {
    ref.onDispose(() => unawaited(_release()));
    return null;
  }

  Future<void> _release() {
    _run++;
    for (final f in _open) {
      f();
    }
    _open.clear();
    final line = _line;
    _line = _api = null;
    _id = null;
    _offering = _again = false;
    return line?.close() ?? Future.value();
  }

  Future<SupportPcApi?> _gateway(int run) async {
    final c = ref.container;
    final hold = c.listen(adminGatewayProvider, (_, _) {});
    _open.add(hold.close);
    final limit = DateTime.now().add(gatewayWait);
    while (run == _run) {
      try {
        final gw = await c.read(adminGatewayProvider.future);
        return gw is SupportGateway ? (gw as SupportGateway).support : null;
      } catch (_) {
        if (!DateTime.now().isBefore(limit)) return null;
        await Future<void>.delayed(const Duration(seconds: 1));
        if (run == _run) c.invalidate(adminGatewayProvider);
      }
    }
    return null;
  }

  /// Biletle görüşmeye katılır; bilet geçersizse ya da servise ulaşılamıyorsa false.
  Future<bool> join(String ticket) async {
    if (state?.live == true) return false;
    await _release();
    final run = _run;
    final api = await _gateway(run);
    if (api == null || run != _run) return false;
    final early = <SupportEvent>[];
    final sub = api.events.listen(
      (e) => _id == null ? early.add(e) : _onEvent(e, run),
      onError: (Object _) {},
      onDone: () => unawaited(_end(SupportEnd.connection, run)),
    );
    _open.add(() => unawaited(sub.cancel()));
    final SupportJoined j;
    try {
      j = await api.join(ticket);
    } catch (_) {
      if (run == _run) await _release();
      return false;
    }
    if (run != _run) return false;
    _api = api;
    _id = j.callId;
    state = SupportCall(
      name: j.name,
      media: j.media,
      state: SupportState.connecting,
    );
    for (final e in early) {
      _onEvent(e, run);
    }
    if (run == _run) unawaited(_offer(run));
    return true;
  }

  Future<void> _offer(int run) async {
    if (_offering) {
      _again = true;
      return;
    }
    _offering = true;
    final api = _api!, id = _id!, media = state!.media;
    final line = _line ??= _Line(
      ref.read(supportPeerFactoryProvider)(),
      up: () => unawaited(api.connected(id).catchError((Object _) {})),
      down: () => _fail(SupportEnd.connectFailed, run),
      // Sonuncusuysa görüşmeyi servis bitirir.
      failed: (m) {
        if (run != _run) return;
        unawaited(api.close(id, m, failed: true).catchError((Object _) {}));
      },
    );
    state = state?.copyWith(peer: line.peer);
    try {
      final sdp = await line.peer.offer(
        media,
        camera: line.peer.camera ?? ref.read(appPrefsProvider).callCamera,
      );
      if (run != _run) return;
      if (sdp == null) {
        await _offered(run);
        return;
      }
      final open = state!.media;
      if (!setEquals(open, media)) await line.peer.keepOnly(open);
      await api.offer(id, sdp);
    } catch (_) {
      _fail(SupportEnd.connectFailed, run);
    }
  }

  Future<void> _offered(int run) async {
    if (run != _run) return;
    _offering = false;
    if (!_again) return;
    _again = false;
    await _offer(run);
  }

  Future<void> _accept(String sdp, int run) async {
    try {
      await _line?.peer.accept(sdp);
    } catch (_) {
      return _fail(SupportEnd.connectFailed, run);
    }
    await _offered(run);
  }

  void _onEvent(SupportEvent e, int run) {
    final now = state;
    if (run != _run || now == null || e.callId != _id) return;
    switch (e) {
      case SupportStateChanged(state: final s, :final media):
        state = now.copyWith(
          state: s,
          media: media,
          since: s == SupportState.active ? DateTime.now() : null,
        );
      case SupportMediaChanged(:final media, :final failed, :final added):
        state = now.copyWith(
          media: media,
          failed: {...now.failed.difference(added), ?failed},
        );
        unawaited(_line?.peer.keepOnly(media));
        if (added.isNotEmpty) unawaited(_offer(run));
      case SupportAddDeclined():
        break; // yalnız kumandaya gider
      case SupportSdp(:final sdp):
        unawaited(_accept(sdp, run));
      case SupportEnded(:final reason):
        unawaited(_end(reason, run));
    }
  }

  void _fail(SupportEnd reason, int run) {
    final api = _api, id = _id;
    if (run != _run || api == null || id == null) return;
    // Servis `support.ended` yollar; ortam o yanıt beklenmeden kapanır.
    unawaited(() async {
      try {
        await api.end(id, reason: reason);
      } catch (_) {}
      await _end(reason, run);
    }());
    unawaited(_line?.peer.keepOnly(const {}));
  }

  /// Mikrofonu ve kamerayı bırakır, sonra servise bildirir: servis göstergeyi ancak bundan sonra kaldırır.
  Future<void> _end(SupportEnd reason, int run) async {
    if (run != _run) return;
    final api = _api, id = _id;
    final released = _release();
    if (ref.mounted) state = state?.copyWith(ended: reason);
    await released;
    if (api == null || id == null) return;
    try {
      await api.left(id);
    } catch (_) {} // bağlantı koptuysa servis bunu zaten biliyor
  }

  Future<void> end() async => _fail(SupportEnd.userEnded, _run);

  Future<void> close(SupportMedium m) async {
    final api = _api, id = _id;
    if (api == null || id == null) return;
    await _line?.peer.keepOnly({...state!.media}..remove(m));
    await api.close(id, m);
  }

  void clear() {
    if (state?.live == false) state = null;
  }
}

final pcSupportCallProvider =
    NotifierProvider<PcSupportCallNotifier, SupportCall?>(
      PcSupportCallNotifier.new,
    );
