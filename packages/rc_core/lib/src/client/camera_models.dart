import 'errors.dart';
import 'pc_models.dart' show asObject;

/// Telefonun hangi kamerası (protocol/README.md §5.16).
enum CameraFacing { front, back }

enum CameraResolution {
  hd('720p'),
  fullHd('1080p');

  const CameraResolution(this.wire);
  final String wire;
}

/// Süren kamera yayınının ayarı. [width]×[height] yatay çekim boyutudur; telefon dikken
/// görüntü dik gelir.
class CameraSettings {
  const CameraSettings({
    required this.facing,
    required this.resolution,
    required this.rotation,
    required this.width,
    required this.height,
    required this.fps,
  });
  final CameraFacing facing;
  final CameraResolution resolution;

  /// Telefonun duruşuna eklenen elle döndürme: 0, 90, 180, 270.
  final int rotation;
  final int width, height, fps;

  static CameraSettings? tryParse(Map<String, Object?> m) {
    if (m case {
      'rotation': final int rotation,
      'width': final int width,
      'height': final int height,
      'fps': final int fps,
    }) {
      final facing = CameraFacing.values
          .where((f) => f.name == m['facing'])
          .firstOrNull;
      final resolution = CameraResolution.values
          .where((r) => r.wire == m['resolution'])
          .firstOrNull;
      if (facing == null || resolution == null) return null;
      return CameraSettings(
        facing: facing,
        resolution: resolution,
        rotation: rotation,
        width: width,
        height: height,
        fps: fps,
      );
    }
    return null;
  }

  factory CameraSettings.fromJson(Object? json) =>
      tryParse(asObject(json, 'camera')) ??
      (throw const RcProtocolMismatchException('camera.* alanları eksik'));
}

/// `camera.start` sonucu: telefonun WebRTC teklifi.
class CameraOffer {
  const CameraOffer({
    required this.sdp,
    required this.encoder,
    required this.settings,
  });
  final String sdp;
  final String encoder;
  final CameraSettings settings;

  factory CameraOffer.fromJson(Object? json) {
    if (asObject(json, 'camera.start') case {
      'sdp': final String sdp,
      'encoder': final String encoder,
    }) {
      return CameraOffer(
        sdp: sdp,
        encoder: encoder,
        settings: CameraSettings.fromJson(json),
      );
    }
    throw const RcProtocolMismatchException('camera.start alanları eksik');
  }
}

sealed class CameraEvent {
  const CameraEvent();

  /// `camera.*` olayı değilse ya da çözülemezse null.
  static CameraEvent? tryParse(String event, Map<String, Object?> data) =>
      switch (event) {
        'camera.stopped' => CameraStopped(
          data['reason'] is String ? data['reason']! as String : 'error',
        ),
        'camera.changed' => switch (CameraSettings.tryParse(data)) {
          final s? => CameraChanged(s),
          null => null,
        },
        _ => null,
      };
}

/// Kamera kapandı: `phone`, `ice`, `camera_lost`, `connection`, `error`.
final class CameraStopped extends CameraEvent {
  const CameraStopped(this.reason);
  final String reason;
}

/// Ayar telefonda değişti.
final class CameraChanged extends CameraEvent {
  const CameraChanged(this.settings);
  final CameraSettings settings;
}
