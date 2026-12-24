import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:rc_core/rc_core.dart' show SupportMedium;

import '../screen/screen_peer.dart' show PeerState;

/// Mikrofon açılamadı (yok, başka uygulamada ya da izin verilmedi).
class SupportMediaException implements Exception {
  const SupportMediaException(this.medium, this.cause);
  final SupportMedium medium;
  final Object cause;
  @override
  String toString() => 'SupportMediaException(${medium.name}): $cause';
}

/// Görüşmenin bir ucu. Teklifi hep bilgisayar yapar. Bir uç yalnız kendi ortamını açar ve onu
/// da ancak kendisine verilen listede varsa açar.
abstract class SupportPeer {
  /// Bilgisayar: mikrofonu ([media] izin veriyorsa) açar ve teklifi döner.
  Future<String> offer(Set<SupportMedium> media);

  /// Bilgisayar: kumandanın cevabını uygular.
  Future<void> accept(String sdp);

  /// Kumanda: mikrofonu ([media] izin veriyorsa) açar ve cevabı döner.
  Future<String> answer(String sdp, Set<SupportMedium> media);

  /// [media]'da olmayan ortamları kapatır; bir daha açmaz.
  Future<void> keepOnly(Set<SupportMedium> media);
  Stream<PeerState> get state;

  /// Bütün ortamları kapatır. Dönünce mikrofon bırakılmıştır.
  Future<void> close();
}

final supportPeerFactoryProvider = Provider<SupportPeer Function()>(
  (ref) => WebRtcSupportPeer.new,
);

/// `flutter_webrtc` ile görüşme ucu. STUN/TURN yok (yalnız yerel ağ), trickle yok. Yankı, gürültü
/// ve ses düzeyi WebRTC'nin kendi ses işlemesindedir.
class WebRtcSupportPeer implements SupportPeer {
  static const gatherTimeout = Duration(seconds: 3);

  static const _mic = {
    'audio': {
      'echoCancellation': true,
      'noiseSuppression': true,
      'autoGainControl': true,
    },
    'video': false,
  };

  final _state = StreamController<PeerState>.broadcast();
  RTCPeerConnection? _pc;
  MediaStream? _local;
  final _remote = <MediaStreamTrack>[];
  SupportMedium? _mine, _theirs;
  var _closed = false;

  /// Mikrofon açılırken doludur; hata vermez.
  Future<void>? _opening;

  @override
  Stream<PeerState> get state => _state.stream;

  @visibleForTesting
  RTCPeerConnection? get connection => _pc;

  Never _gone() => throw StateError('kapandı');

  Future<RTCPeerConnection> _create() async {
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
    pc.onTrack = (e) {
      _remote.add(e.track);
      if (_theirs == null) e.track.enabled = false; // bu arada kapatıldı
    };
    pc.onConnectionState = (s) {
      if (_state.isClosed) return;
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

  Future<MediaStreamTrack> _openMic(SupportMedium medium) async {
    if (_closed) _gone();
    final done = Completer<void>();
    _opening = done.future;
    try {
      return await _captureMic(medium);
    } finally {
      _opening = null;
      done.complete();
    }
  }

  Future<MediaStreamTrack> _captureMic(SupportMedium medium) async {
    final MediaStream s;
    try {
      s = await navigator.mediaDevices.getUserMedia(_mic);
    } catch (e) {
      throw SupportMediaException(medium, e);
    }
    _local = s;
    if (_closed || _mine != medium) {
      await _stopLocal(); // açılırken kapatıldı
      if (_closed) _gone();
      throw SupportMediaException(medium, StateError('kapatıldı'));
    }
    return s.getAudioTracks().firstOrNull ??
        (throw SupportMediaException(medium, StateError('ses kaynağı yok')));
  }

  Future<void> _stopLocal() async {
    final s = _local;
    _local = null;
    if (s == null) return;
    for (final t in s.getTracks()) {
      await t.stop();
    }
    await s.dispose();
  }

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
    await gathered.future.timeout(gatherTimeout, onTimeout: () {});
    return (await pc.getLocalDescription())?.sdp ?? d.sdp!;
  }

  @override
  Future<String> offer(Set<SupportMedium> media) async {
    _mine = media.contains(SupportMedium.pcMic) ? SupportMedium.pcMic : null;
    _theirs = media.contains(SupportMedium.adminMic)
        ? SupportMedium.adminMic
        : null;
    final pc = await _create();
    final receive = _theirs != null;
    if (_mine case final m?) {
      await pc.addTransceiver(
        track: await _openMic(m),
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(
          direction: receive
              ? TransceiverDirection.SendRecv
              : TransceiverDirection.SendOnly,
          streams: [_local!],
        ),
      );
    } else {
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
    }
    return _localSdp(pc, pc.createOffer);
  }

  @override
  Future<void> accept(String sdp) async {
    if (_closed) _gone();
    await _pc!.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
  }

  @override
  Future<String> answer(String sdp, Set<SupportMedium> media) async {
    _mine = media.contains(SupportMedium.adminMic)
        ? SupportMedium.adminMic
        : null;
    _theirs = media.contains(SupportMedium.pcMic) ? SupportMedium.pcMic : null;
    final pc = await _create();
    await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
    if (_mine case final m?) await pc.addTrack(await _openMic(m), _local!);
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await Helper.setSpeakerphoneOnButPreferBluetooth();
      } catch (_) {} // ses yine telefonun seçtiği yerden çalar
    }
    return _localSdp(pc, pc.createAnswer);
  }

  @override
  Future<void> keepOnly(Set<SupportMedium> media) async {
    if (_mine case final m? when !media.contains(m)) {
      _mine = null;
      await _opening; // açılış bitince kendisi kapatır
      await _stopLocal();
    }
    if (_theirs case final t? when !media.contains(t)) {
      _theirs = null;
      for (final track in _remote) {
        track.enabled = false;
      }
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _opening;
      await _stopLocal();
    } catch (e) {
      debugPrint('mikrofon kapatılamadı: $e');
    }
    for (final f in [_pc?.close, _pc?.dispose]) {
      try {
        await f?.call();
      } catch (_) {}
    }
    await _state.close();
  }
}
