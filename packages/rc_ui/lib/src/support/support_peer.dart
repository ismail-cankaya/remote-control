import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:rc_core/rc_core.dart' show SupportMedium;

import '../screen/screen_peer.dart' show PeerState;

/// Bilgisayara bağlı bir kamera.
typedef SupportCamera = ({String id, String name});

/// Görüşmenin bir ucu. Teklifi hep bilgisayar yapar. Bir uç yalnız kendi ortamlarını açar ve onları
/// da ancak kendisine verilen listede varsa açar. Ortam eklenince [offer] ve [answer] yeniden
/// çağrılır; açık ortamlar kesilmez. Açılamayan ortam görüşmeyi durdurmaz;
/// [failures]'ta bildirilir.
abstract class SupportPeer {
  /// Bilgisayar: izin verilen ortamlarını açar ve teklifi döner; [camera]: tercih edilen kamera.
  /// Hiçbir ortam açılamadıysa null.
  Future<String?> offer(Set<SupportMedium> media, {String? camera});

  /// Bilgisayar: kumandanın cevabını uygular.
  Future<void> accept(String sdp);

  /// Kumanda: izin verilen ortamlarını açar ve cevabı döner.
  Future<String> answer(String sdp, Set<SupportMedium> media);

  /// [media]'da olmayan ortamları kapatır; yeni anlaşma olmadan açmaz. Dönünce mikrofon ve kamera bırakılmıştır.
  Future<void> keepOnly(Set<SupportMedium> media);
  Stream<PeerState> get state;

  /// Bu uçta açılamayan ya da görüntü vermeyen ortamlar.
  Stream<SupportMedium> get failures;

  /// Gösterilebilecek görüntüler değişince haber verir.
  Listenable get videos;

  /// [m]'nin görüntüsü (BoxFit.contain); yoksa null.
  Widget? video(SupportMedium m);

  /// Bilgisayarın kameraları ve açık olanı.
  Future<List<SupportCamera>> cameras();
  String? get camera;

  /// Bilgisayar: açık kamerayı değiştirir. Açılamazsa eskisi sürer ve hata verir.
  Future<void> useCamera(String id);

  /// Telefon: ön ve arka kamera arasında geçer.
  Future<void> flipCamera();

  /// Bütün ortamları kapatır. Dönünce mikrofon ve kamera bırakılmıştır.
  Future<void> close();
}

final supportPeerFactoryProvider = Provider<SupportPeer Function()>(
  (ref) => WebRtcSupportPeer.new,
);

/// Uygulamanın kendi sanal kamerası (ADR-0061). Başka kamera varken kendiliğinden seçilmez:
/// yöneticinin gönderdiği görüntü ona geri gitmesin.
const _virtualCamera = 'Remote Control Kamera';

/// Kendiliğinden açılacak kamera: [preferred] takılıysa o, değilse ilk gerçek kamera.
@visibleForTesting
String? pickCamera(List<SupportCamera> all, String? preferred) =>
    all.where((c) => c.id == preferred).firstOrNull?.id ??
    all.where((c) => !c.name.contains(_virtualCamera)).firstOrNull?.id;

/// `flutter_webrtc` ile görüşme ucu. STUN/TURN yok (yalnız yerel ağ), trickle yok. Yankı, gürültü
/// ve ses düzeyi WebRTC'nin kendi ses işlemesindedir; görüntünün kalitesini bağlantıya göre o
/// ayarlar, burada yalnız üst sınır verilir.
class WebRtcSupportPeer implements SupportPeer {
  WebRtcSupportPeer({
    @visibleForTesting Future<MediaStream> Function(String? id)? openCamera,
  }) : _openCamera = openCamera ?? _getCamera;

  final Future<MediaStream> Function(String? id) _openCamera;

  static const gatherTimeout = Duration(seconds: 3);

  /// Bağlandıktan sonra kamera bu sürede hiç kare vermezse açılamamış sayılır.
  static const cameraTimeout = Duration(seconds: 8);
  static const maxVideoBitrate = 2500000;

  static const _mic = {
    'echoCancellation': true,
    'noiseSuppression': true,
    'autoGainControl': true,
  };

  final _state = StreamController<PeerState>.broadcast();
  final _failures = StreamController<SupportMedium>.broadcast();
  final _videos = _Notifier();
  RTCPeerConnection? _pc;

  /// Bu ucun açık ortamları.
  final _local = <SupportMedium, MediaStream>{};
  final _senders = <SupportMedium, RTCRtpSender>{};

  /// Bilgisayar: ses (false) ve görüntü (true) hatları. Kapanıp açılan ortam aynı hattı kullanır.
  final _lines = <bool, RTCRtpTransceiver>{};
  final _remote = <SupportMedium, (MediaStreamTrack, MediaStream?)>{};
  final _renderers = <SupportMedium, RTCVideoRenderer>{};

  /// Açılmasına izin verilenler; yalnız yeni anlaşmada artar.
  var _allowed = <SupportMedium>{};
  var _pcSide = false;
  var _closed = false;
  var _front = true;
  String? _camera;
  Timer? _cameraCheck;
  MediaStream? _checked;
  var _connected = false;

  /// Cihaz açılırken ya da değişirken doludur; hata vermez.
  Future<void>? _opening;

  @override
  Stream<PeerState> get state => _state.stream;
  @override
  Stream<SupportMedium> get failures => _failures.stream;
  @override
  Listenable get videos => _videos;
  @override
  String? get camera => _camera;

  @visibleForTesting
  RTCPeerConnection? get connection => _pc;

  Never _gone() => throw StateError('kapandı');

  static SupportMedium _medium({required bool pc, required bool video}) => video
      ? (pc ? SupportMedium.pcCam : SupportMedium.adminCam)
      : (pc ? SupportMedium.pcMic : SupportMedium.adminMic);

  Future<RTCPeerConnection> _create() async {
    if (_closed) _gone();
    if (_pc case final pc?) return pc;
    final pc = await createPeerConnection({
      'iceServers': <Object>[],
      'sdpSemantics': 'unified-plan',
    });
    if (_closed) {
      await pc.close();
      await pc.dispose();
      _gone();
    }
    _pc = pc;
    pc.onTrack = (e) => unawaited(_onTrack(e));
    pc.onConnectionState = (s) {
      if (_state.isClosed) return;
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _connected = true;
        _watchCamera();
      }
      _state.add(switch (s) {
        RTCPeerConnectionState.RTCPeerConnectionStateConnected =>
          PeerState.connected,
        RTCPeerConnectionState.RTCPeerConnectionStateDisconnected =>
          PeerState.disconnected,
        RTCPeerConnectionState.RTCPeerConnectionStateFailed => PeerState.failed,
        RTCPeerConnectionState.RTCPeerConnectionStateClosed => PeerState.closed,
        _ => PeerState.connecting,
      });
    };
    return pc;
  }

  Future<void> _onTrack(RTCTrackEvent e) async {
    final m = _medium(pc: !_pcSide, video: e.track.kind == 'video');
    _remote[m] = (e.track, e.streams.firstOrNull);
    await _receive(m);
  }

  /// Karşıdan gelen ortamı izne göre açar ya da susturur.
  Future<void> _receive(SupportMedium m) async {
    final r = _remote[m];
    if (r == null) return;
    final on = _allowed.contains(m);
    r.$1.enabled = on;
    if (r.$2 case final s? when on && m.video) await _show(m, s);
  }

  /// Hattın yönü değişmediyse yeniden açılan ortam için `onTrack` gelmez.
  Future<void> _receiveAll() async {
    for (final m in _remote.keys.toList()) {
      await _receive(m);
    }
  }

  // --- Görüntü ---

  Future<void> _show(SupportMedium m, MediaStream s) async {
    try {
      final old = _renderers[m];
      if (old != null) {
        old.srcObject = s;
        return;
      }
      final r = RTCVideoRenderer();
      await r.initialize();
      if (_closed || !_allowed.contains(m) || _renderers.containsKey(m)) {
        await r.dispose();
        return;
      }
      r.srcObject = s;
      _renderers[m] = r;
      _videos.notify();
    } catch (e) {
      debugPrint('görüntü açılamadı: $e');
    }
  }

  Future<void> _hide(SupportMedium m) async {
    final r = _renderers.remove(m);
    if (r == null) return;
    _videos.notify();
    try {
      r.srcObject = null;
      await r.dispose();
    } catch (_) {}
  }

  @override
  Widget? video(SupportMedium m) => switch (_renderers[m]) {
    final r? => RTCVideoView(
      r,
      key: ObjectKey(r),
      mirror: _local.containsKey(m) && (_pcSide || _front),
      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
    ),
    null => null,
  };

  // --- Bu ucun ortamları ---

  /// [f] sürerken [_opening] doludur; kapatma onu bekler.
  Future<T> _device<T>(Future<T> Function() f) async {
    while (_opening != null) {
      await _opening;
    }
    if (_closed) _gone();
    final done = Completer<void>();
    _opening = done.future;
    try {
      return await f();
    } finally {
      _opening = null;
      done.complete();
    }
  }

  /// İzin verilmişse [m]'yi açar. Açılamazsa bildirir ve null döner.
  Future<MediaStreamTrack?> _open(SupportMedium m) async {
    if (!_allowed.contains(m)) return null;
    try {
      return await _device(() async {
        final s = await _capture(m);
        _local[m] = s;
        if (_closed || !_allowed.contains(m)) {
          await _release(m); // açılırken kapatıldı
          return null;
        }
        final track = m.video
            ? s.getVideoTracks().firstOrNull
            : s.getAudioTracks().firstOrNull;
        if (track == null) throw StateError('cihaz yok');
        if (m.video) await _show(m, s);
        return track;
      });
    } catch (e) {
      if (_closed) _gone();
      debugPrint('${m.name} açılamadı: $e');
      await _fail(m);
      return null;
    }
  }

  Future<void> _fail(SupportMedium m) async {
    if (_closed || !_allowed.remove(m)) return;
    await _release(m);
    if (!_failures.isClosed) _failures.add(m);
  }

  Future<MediaStream> _capture(SupportMedium m) async {
    if (!m.video) {
      return navigator.mediaDevices.getUserMedia({
        'audio': _mic,
        'video': false,
      });
    }
    if (_pcSide) {
      final all = await cameras();
      _camera = pickCamera(all, _camera);
      if (_camera == null) throw StateError('kamera yok');
    } else {
      _front = true;
    }
    return _openCamera(_camera);
  }

  static Future<MediaStream> _getCamera(String? id) =>
      navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          if (id == null) 'facingMode': 'user',
          'mandatory': {
            'minWidth': '1280',
            'minHeight': '720',
            'minFrameRate': '30',
          },
          'optional': [
            if (id != null) {'sourceId': id},
          ],
        },
      });

  /// Birinin hatası ötekilerin kapanmasını engellemez.
  static Future<void> _stop(MediaStream s) async {
    for (final f in [for (final t in s.getTracks()) t.stop, s.dispose]) {
      try {
        await f();
      } catch (e) {
        debugPrint('ortam kapatılamadı: $e');
      }
    }
  }

  Future<void> _release(SupportMedium m) async {
    final s = _local.remove(m);
    await _hide(m);
    if (s != null) await _stop(s);
  }

  @override
  Future<List<SupportCamera>> cameras() async => [
    for (final d in await navigator.mediaDevices.enumerateDevices())
      if (d.kind == 'videoinput') (id: d.deviceId, name: d.label),
  ];

  @override
  Future<void> useCamera(String id) => _device(() async {
    final m = SupportMedium.pcCam;
    final sender = _senders[m];
    if (id == _camera || sender == null || !_local.containsKey(m)) return;
    final s = await _openCamera(id);
    try {
      final track = s.getVideoTracks().firstOrNull;
      if (track == null) throw StateError('kamera yok');
      if (_closed || !_allowed.contains(m)) return await _stop(s);
      await sender.replaceTrack(track);
    } catch (_) {
      await _stop(s);
      rethrow;
    }
    final old = _local[m];
    _local[m] = s;
    _camera = id;
    await _show(m, s);
    _videos.notify();
    if (old != null) await _stop(old);
  });

  @override
  Future<void> flipCamera() => _device(() async {
    final t = _local[SupportMedium.adminCam]?.getVideoTracks().firstOrNull;
    if (t == null) return;
    _front = await Helper.switchCamera(t);
    _videos.notify();
  });

  /// Kamera başka uygulamadaysa Android açılışta hata vermez, yalnız kare gelmez.
  void _watchCamera() {
    final m = _medium(pc: _pcSide, video: true);
    final s = _local[m];
    if (!_connected || s == null || s == _checked) return;
    _checked = s;
    _cameraCheck?.cancel();
    unawaited(() async {
      int? before; // hat yeniden kullanıldıysa sayaç sıfırdan başlamaz
      try {
        before = await _framesSent(m);
      } catch (_) {}
      if (_closed || _local[m] != s) return;
      _cameraCheck = Timer(cameraTimeout, () async {
        try {
          if (_local[m] == s && await _framesSent(m) == (before ?? 0)) {
            await _fail(m);
          }
        } catch (_) {} // sayaç okunamadı: açık sayılır
      });
    }());
  }

  /// Gönderilen kare sayısı; bilinmiyorsa null.
  Future<int?> _framesSent(SupportMedium m) async {
    final reports = await _senders[m]?.getStats();
    for (final r in reports ?? const <StatsReport>[]) {
      if (r.type != 'outbound-rtp') continue;
      final n = r.values['framesEncoded'];
      if (n is num) return n.toInt();
    }
    return null;
  }

  // --- Anlaşma ---

  Future<String> _localSdp(
    RTCPeerConnection pc,
    Future<RTCSessionDescription> Function(Map<String, dynamic>) create,
  ) async {
    final gathered = Completer<void>();
    pc.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !gathered.isCompleted) {
        gathered.complete();
      }
    };
    final d = await create(<String, dynamic>{});
    await pc.setLocalDescription(d);
    // Bağlantı kuruluysa yeni aday toplanmaz; "bitti" olayı da gelmez.
    if (!_connected) {
      await gathered.future.timeout(gatherTimeout, onTimeout: () {});
    }
    return (await pc.getLocalDescription())?.sdp ?? d.sdp!;
  }

  /// Zayıf bağlantıda WebRTC kareyi ve çözünürlüğü birlikte düşürür.
  Future<void> _limitVideo() async {
    final sender = _senders[_medium(pc: _pcSide, video: true)];
    if (sender == null) return;
    try {
      // Okunan ayar geri yazılmaz: içindeki sıfırlar (ör. maxFramerate) sınır sayılıyor.
      final ok = await sender.setParameters(
        RTCRtpParameters(
          degradationPreference: RTCDegradationPreference.BALANCED,
          encodings: [RTCRtpEncoding(maxBitrate: maxVideoBitrate)],
        ),
      );
      if (!ok) debugPrint('görüntü sınırı kabul edilmedi');
    } catch (e) {
      debugPrint('görüntü sınırı verilemedi: $e');
    }
  }

  @override
  Future<String?> offer(Set<SupportMedium> media, {String? camera}) async {
    _pcSide = true;
    _allowed = {...media};
    _camera = camera;
    final pc = await _create();
    var any = false;
    for (final video in const [false, true]) {
      final mine = _medium(pc: true, video: video);
      final fresh = _local[mine] == null;
      final track = fresh ? await _open(mine) : null;
      final receive = _allowed.contains(_medium(pc: false, video: video));
      final send = _local[mine] != null;
      final line = _lines[video];
      if (line != null) {
        if (send && track != null) await _attach(pc, mine, track);
        await line.setDirection(
          send
              ? (receive
                    ? TransceiverDirection.SendRecv
                    : TransceiverDirection.SendOnly)
              : (receive
                    ? TransceiverDirection.RecvOnly
                    : TransceiverDirection.Inactive),
        );
        any = true;
        continue;
      }
      if (!send && !receive) continue;
      any = true;
      final kind = video
          ? RTCRtpMediaType.RTCRtpMediaTypeVideo
          : RTCRtpMediaType.RTCRtpMediaTypeAudio;
      if (!send || track == null) {
        _lines[video] = await pc.addTransceiver(
          kind: kind,
          init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
        );
        continue;
      }
      final t = _lines[video] = await pc.addTransceiver(
        track: track,
        kind: kind,
        init: RTCRtpTransceiverInit(
          direction: receive
              ? TransceiverDirection.SendRecv
              : TransceiverDirection.SendOnly,
          streams: [_local[mine]!],
        ),
      );
      _senders[mine] = t.sender;
    }
    return any ? _localSdp(pc, pc.createOffer) : null;
  }

  /// Açılan ortamı hattına bağlar. Hat daha önce gönderdiyse aynı göndericiyle sürer; yoksa
  /// `addTrack` boş duran hattı kullanır.
  Future<void> _attach(
    RTCPeerConnection pc,
    SupportMedium m,
    MediaStreamTrack track,
  ) async {
    final stream = _local[m];
    if (stream == null) return; // bu arada kapatıldı
    if (_senders[m] case final sender?) {
      await sender.replaceTrack(track);
    } else {
      _senders[m] = await pc.addTrack(track, stream);
    }
  }

  @override
  Future<void> accept(String sdp) async {
    if (_closed) _gone();
    await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
    await _receiveAll();
    await _limitVideo();
    _watchCamera();
  }

  @override
  Future<String> answer(String sdp, Set<SupportMedium> media) async {
    _allowed = {...media};
    final pc = await _create();
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    await _receiveAll();
    final first = !_connected;
    for (final m in const [SupportMedium.adminMic, SupportMedium.adminCam]) {
      if (_local.containsKey(m)) continue;
      final track = await _open(m);
      if (track != null) await _attach(pc, m, track);
    }
    if (first && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Helper.setSpeakerphoneOnButPreferBluetooth();
      } catch (_) {} // ses yine telefonun seçtiği yerden çalar
    }
    final d = await _localSdp(pc, pc.createAnswer);
    await _limitVideo();
    _watchCamera();
    return d;
  }

  @override
  Future<void> keepOnly(Set<SupportMedium> media) async {
    final off = _allowed.difference(media);
    if (off.isEmpty) return;
    _allowed = _allowed.intersection(media);
    while (_opening != null) {
      await _opening; // açılış bitince kendisi de kapatır
    }
    for (final m in off) {
      await _release(m);
    }
    for (final m in off) {
      _remote[m]?.$1.enabled = false;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _cameraCheck?.cancel();
    while (_opening != null) {
      await _opening;
    }
    for (final m in _local.keys.toList()) {
      try {
        await _release(m);
      } catch (e) {
        debugPrint('${m.name} kapatılamadı: $e');
      }
    }
    for (final m in _renderers.keys.toList()) {
      await _hide(m);
    }
    for (final f in [_pc?.close, _pc?.dispose]) {
      try {
        await f?.call();
      } catch (_) {}
    }
    await _state.close();
    await _failures.close();
  }
}

class _Notifier extends ChangeNotifier {
  void notify() => notifyListeners();
}
