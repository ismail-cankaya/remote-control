import 'camera_models.dart';
import 'connection.dart';

/// Telefon kamerasının sinyalleşmesi (protocol/README.md §5.16, ADR-0061). Görüntü WebRTC ile
/// akar. Kamerayı yalnız telefondaki kullanıcı başlatır; başlatılmamışsa [start]
/// `permission_denied {reason: camera_not_started}` alır.
class CameraClient {
  CameraClient(this._c);

  final RcConnection _c;

  /// Kameranın açılması (≤ 6 sn) + aday toplama (≤ 2 sn) + pay.
  static const startTimeout = Duration(seconds: 20);

  Stream<CameraEvent> get events => _c.events
      .map((e) => CameraEvent.tryParse(e.event, e.data))
      .where((e) => e != null)
      .cast<CameraEvent>();

  Future<CameraOffer> start() async => CameraOffer.fromJson(
    await _c.requestWithTimeout('camera.start', const {}, startTimeout),
  );

  Future<void> answer(String sdp) => _c.request('camera.answer', {'sdp': sdp});

  Future<CameraSettings> configure({
    CameraFacing? facing,
    CameraResolution? resolution,
    int? rotation,
  }) async => CameraSettings.fromJson(
    await _c.requestWithTimeout('camera.configure', {
      'facing': ?facing?.name,
      'resolution': ?resolution?.wire,
      'rotation': ?rotation,
    }, startTimeout),
  );

  Future<void> stop() => _c.request('camera.stop');
}
