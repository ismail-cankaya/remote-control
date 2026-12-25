import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../camera/camera_session.dart' show CameraPeer;
import 'input/input_event.dart';
import 'last_frame.dart';
import 'screen_peer.dart';

/// `flutter_webrtc` ile ajanın H.264 izini alan ve `input` DataChannel'ına yazan eş.
/// STUN/TURN yok (yalnız yerel ağ); trickle yok: cevap aday toplama bitince gönderilir.
class WebRtcScreenPeer implements ScreenPeer, CameraPeer {
  WebRtcScreenPeer();

  static const gatherTimeout = Duration(seconds: 3);

  final _renderer = RTCVideoRenderer();
  final _state = StreamController<PeerState>.broadcast();
  final _stats = StreamController<ScreenStats>.broadcast();
  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  MediaStream? _stream;
  Timer? _poll;
  bool _closed = false;
  bool _rendererReady = false;

  @override
  String? videoTrackId;

  @override
  Stream<PeerState> get state => _state.stream;
  @override
  Stream<ScreenStats> get stats => _stats.stream;

  @override
  Future<String> answer(String offerSdp) async {
    await _renderer.initialize();
    _rendererReady = true;
    final pc = _pc = await createPeerConnection({
      'iceServers': <Object>[],
      'sdpSemantics': 'unified-plan',
    });
    pc.onTrack = (e) async {
      if (e.track.kind != 'video') return;
      videoTrackId = e.track.id;
      if (e.streams.isNotEmpty) {
        _stream = e.streams.first;
      } else {
        _stream ??= await createLocalMediaStream('screen');
        await _stream!.addTrack(e.track);
      }
      _renderer.srcObject = _stream;
    };
    pc.onDataChannel = (ch) {
      if (ch.label == 'input') _dc = ch;
      if (ch.label == 'record') _onRecord(ch);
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
    final local = await pc.getLocalDescription();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _pollStats());
    return local?.sdp ?? ans.sdp!;
  }

  final _recording = StreamController<Uint8List?>.broadcast();
  @override
  Stream<Uint8List?> get recording => _recording.stream;

  void _onRecord(RTCDataChannel ch) {
    ch
      ..onMessage = (m) {
        if (m.isBinary && !_recording.isClosed) _recording.add(m.binary);
      }
      ..onDataChannelState = (s) {
        if (s == RTCDataChannelState.RTCDataChannelClosed &&
            !_recording.isClosed) {
          _recording.add(null);
        }
      };
  }

  Future<void> _pollStats() async {
    final pc = _pc;
    if (pc == null || _closed) return;
    final reports = await pc.getStats();
    double? rtt;
    Map<dynamic, dynamic>? video;
    for (final r in reports) {
      final v = r.values;
      if (r.type == 'candidate-pair' &&
          v['state'] == 'succeeded' &&
          v['currentRoundTripTime'] is num) {
        rtt = (v['currentRoundTripTime'] as num).toDouble();
      } else if (r.type == 'inbound-rtp' &&
          (v['kind'] == 'video' || v['mediaType'] == 'video')) {
        video = v;
      }
    }
    if (video == null || _stats.isClosed) return;
    double? d(String k) => (video![k] as num?)?.toDouble();
    _stats.add(
      ScreenStats(
        fps: (d('framesPerSecond') ?? 0).round(),
        latencyMs: latencyMs(
          roundTripTime: rtt,
          jitterBufferDelay: d('jitterBufferDelay'),
          jitterBufferEmittedCount: video['jitterBufferEmittedCount'] as num?,
          totalDecodeTime: d('totalDecodeTime'),
          framesDecoded: video['framesDecoded'] as num?,
        ),
      ),
    );
  }

  @override
  Widget view() => RTCVideoView(
    _renderer,
    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
  );

  /// Eklenti kareyi hep aynı geçici dosyaya yazar: çekimler sıraya girer.
  static Future<void> _captures = Future.value();
  bool _captured = false;

  static const captureTimeout = Duration(seconds: 1);

  @override
  Future<Uint8List?> captureFrame() {
    final track = _stream?.getVideoTracks().firstOrNull;
    if (track == null || _closed) return Future.value();
    final done = _captures.then((_) async {
      _captured = true;
      try {
        return (await track.captureFrame().timeout(captureTimeout))
            .asUint8List();
      } catch (_) {
        return null; // yeni kare gelmedi
      } finally {
        await deleteFrameFile();
      }
    });
    _captures = done.then((_) {});
    return done;
  }

  @override
  void send(InputEvent e) {
    final dc = _dc;
    if (dc == null || dc.state != RTCDataChannelState.RTCDataChannelOpen) {
      return;
    }
    dc.send(RTCDataChannelMessage(jsonEncode(e.toJson())));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _poll?.cancel();
    try {
      await _dc?.close();
      await _pc?.close();
    } catch (_) {}
    if (_rendererReady) {
      _renderer.srcObject = null;
      await _renderer.dispose();
    }
    await _stream?.dispose();
    if (_captured) {
      await deleteFrameFile(); // süresi dolan çekim geç yazmış olabilir
    }
    await _recording.close();
    await _state.close();
    await _stats.close();
  }
}
