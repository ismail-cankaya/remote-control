import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:rc_core/rc_core.dart';

import '../screen/screen_peer.dart' show PeerState;

/// Ajanın teklifine cevap veren, kol durumunu yazan ve titreşimi okuyan eş.
abstract class GamepadPeer {
  Future<String> answer(String offerSdp);

  /// Kanal açık değilse ya da dolduysa mesaj düşer; sonraki zaten tam durumdur.
  void send(Uint8List message);
  Stream<PadRumble> get rumble;

  /// `connected`, kanal açılınca gelir.
  Stream<PeerState> get state;
  Future<void> close();
}

final gamepadPeerFactoryProvider = Provider<GamepadPeer Function()>(
  (ref) => WebRtcGamepadPeer.new,
);

/// Görüntüsüz WebRTC (ADR-0040 §8); ağ kuralları ekran yayınıyla aynı.
class WebRtcGamepadPeer implements GamepadPeer {
  static const gatherTimeout = Duration(seconds: 3);

  /// Ağ yavaşlayınca eski durumlar birikmesin.
  static const _maxBuffered = 1024;

  final _state = StreamController<PeerState>.broadcast();
  final _rumble = StreamController<PadRumble>.broadcast();
  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  bool _closed = false;

  @override
  Stream<PeerState> get state => _state.stream;
  @override
  Stream<PadRumble> get rumble => _rumble.stream;

  void _emit(PeerState s) {
    if (!_state.isClosed) _state.add(s);
  }

  @override
  Future<String> answer(String offerSdp) async {
    final pc = await createPeerConnection({
      'iceServers': <Object>[],
      'sdpSemantics': 'unified-plan',
    });
    if (_closed) {
      await pc.close();
      await pc.dispose();
      throw StateError('kapandı');
    }
    _pc = pc;
    pc.onDataChannel = (ch) {
      if (ch.label != 'gamepad') return;
      _dc = ch;
      ch.onMessage = (m) {
        if (!m.isBinary || _rumble.isClosed) return;
        if (PadRumble.tryParse(m.binary) case final r?) _rumble.add(r);
      };
      ch.onDataChannelState = (s) {
        if (s == RTCDataChannelState.RTCDataChannelOpen) {
          _emit(PeerState.connected);
        }
      };
      if (ch.state == RTCDataChannelState.RTCDataChannelOpen) {
        _emit(PeerState.connected);
      }
    };
    pc.onConnectionState = (s) {
      switch (s) {
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _emit(PeerState.disconnected);
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _emit(PeerState.failed);
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          _emit(PeerState.closed);
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          // Kopup geri gelen bağlantı; ilk açılışta kanal beklenir.
          if (_dc?.state == RTCDataChannelState.RTCDataChannelOpen) {
            _emit(PeerState.connected);
          }
        default:
          break;
      }
    };
    final gathered = Completer<void>();
    pc.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !gathered.isCompleted) {
        gathered.complete();
      }
    };
    await pc.setRemoteDescription(RTCSessionDescription(offerSdp, 'offer'));
    final ans = await pc.createAnswer(<String, dynamic>{});
    await pc.setLocalDescription(ans);
    await gathered.future.timeout(gatherTimeout, onTimeout: () {});
    return (await pc.getLocalDescription())?.sdp ?? ans.sdp!;
  }

  @override
  void send(Uint8List message) {
    final dc = _dc;
    if (_closed ||
        dc == null ||
        dc.state != RTCDataChannelState.RTCDataChannelOpen ||
        (dc.bufferedAmount ?? 0) > _maxBuffered) {
      return;
    }
    unawaited(
      dc
          .send(RTCDataChannelMessage.fromBinary(message))
          .catchError((Object _) {}),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    // dispose olmadan yerel eş ve olay kanalları bellekte kalır.
    for (final f in [_dc?.close, _pc?.close, _pc?.dispose]) {
      try {
        await f?.call();
      } catch (_) {}
    }
    await _state.close();
    await _rumble.close();
  }
}
