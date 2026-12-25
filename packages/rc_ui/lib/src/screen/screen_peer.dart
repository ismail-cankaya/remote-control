import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'input/input_event.dart';
import 'webrtc_screen_peer.dart';

/// Kumanda tarafı WebRTC bağlantı durumu.
enum PeerState { connecting, connected, disconnected, failed, closed }

/// Saniyede bir ölçülen yayın istatistikleri.
class ScreenStats {
  const ScreenStats({required this.fps, required this.latencyMs});
  final int fps;

  /// Ağ (RTT/2) + titreşim tamponu + çözme; yakalama ve kodlama dahil değil.
  final int latencyMs;
}

/// Tahmini gecikme (ms): aday çifti `currentRoundTripTime/2` +
/// `jitterBufferDelay/jitterBufferEmittedCount` + `totalDecodeTime/framesDecoded`.
/// Eksik ya da sıfır sayaçlı bileşen 0 sayılır.
int latencyMs({
  double? roundTripTime,
  double? jitterBufferDelay,
  num? jitterBufferEmittedCount,
  double? totalDecodeTime,
  num? framesDecoded,
}) {
  var s = (roundTripTime ?? 0) / 2;
  if (jitterBufferDelay != null && (jitterBufferEmittedCount ?? 0) > 0) {
    s += jitterBufferDelay / jitterBufferEmittedCount!;
  }
  if (totalDecodeTime != null && (framesDecoded ?? 0) > 0) {
    s += totalDecodeTime / framesDecoded!;
  }
  return (s * 1000).round();
}

/// Ajanın teklifine cevap veren, videoyu gösteren ve `input` DataChannel'ına yazan eş.
abstract class ScreenPeer {
  /// Teklifi uygular; aday toplama bitince (ya da süre dolunca) cevap SDP'sini döner.
  Future<String> answer(String offerSdp);

  /// Video (BoxFit.contain).
  Widget view();

  /// Yayının o anki karesi (sıkıştırılmış); alınamazsa null. Diskte iz bırakmaz.
  Future<Uint8List?> captureFrame();

  /// DataChannel açık değilse olay düşer.
  void send(InputEvent e);

  /// `record` DataChannel'ının mesajları; null: kanal kapandı (ADR-0096).
  Stream<Uint8List?> get recording;

  Stream<ScreenStats> get stats;
  Stream<PeerState> get state;
  Future<void> close();
}

typedef ScreenPeerFactory = ScreenPeer Function();

/// Varsayılan gerçek WebRTC eşi; testlerde sahtesiyle değiştirilir.
final screenPeerFactoryProvider = Provider<ScreenPeerFactory>(
  (ref) => WebRtcScreenPeer.new,
);
