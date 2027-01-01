import 'connection.dart';
import 'pc_models.dart' show asObject;
import 'screen_models.dart';

/// Ajanın ekran yayını sinyalleşmesi (protocol/README.md §5.10). Görüntü ve giriş
/// WebRTC ile akar; bu sınıf yalnız WebSocket üzerindeki istek ve olayları taşır.
class ScreenClient {
  ScreenClient(this._c);

  final RcConnection _c;

  /// PC'de yönetici onayı `prompt` yöntemiyle beklenirken soru 60 sn açık kalır.
  static const elevateTimeout = Duration(seconds: 75);

  /// Ajanın en kötü süresinin üstünde. PC: yardımcı boruları (≤ 10 sn) + configure (≤ 10 sn) +
  /// aday toplama (≤ 2 sn); Android: telefonda onay (≤ 60 sn) + kurulum. Kumanda erken
  /// vazgeçerse ajan yayını sahipsiz kurardı.
  static const startTimeout = Duration(seconds: 75);

  Stream<ScreenEvent> get events => _c.events
      .map((e) => ScreenEvent.tryParse(e.event, e.data))
      .where((e) => e != null)
      .cast<ScreenEvent>();

  Future<List<MonitorInfo>> monitors() async {
    final list = asObject(
      await _c.request('screen.monitors'),
      'screen.monitors',
    )['monitors'];
    if (list is! List) return const [];
    return [for (final m in list) MonitorInfo.fromJson(m)];
  }

  /// [hideIndicator]: "yönetici olarak bağlan" (ADR-0029). PC izin vermiyorsa
  /// `permission_denied {reason: indicator_not_allowed}`.
  Future<ScreenOffer> start({
    int monitor = 0,
    ScreenQuality quality = ScreenQuality.medium,
    bool hideIndicator = false,
  }) async => ScreenOffer.fromJson(
    await _c.requestWithTimeout('screen.start', {
      'monitor': monitor,
      'quality': quality.name,
      if (hideIndicator) 'hideIndicator': true,
    }, startTimeout),
  );

  Future<void> answer(String sdp) => _c.request('screen.answer', {'sdp': sdp});

  Future<ScreenConfig> configure({
    int? monitor,
    ScreenQuality? quality,
  }) async => ScreenConfig.fromJson(
    await _c.requestWithTimeout('screen.configure', {
      'monitor': ?monitor,
      'quality': ?quality?.name,
    }, startTimeout),
  );

  /// `password` yönteminde [password] gerekir; `prompt` yönteminde PC'deki kullanıcı
  /// karar verene kadar (≤ 60 sn) bekler.
  Future<void> elevate({String? password}) => _c.requestWithTimeout(
    'screen.elevate',
    {'password': ?password},
    elevateTimeout,
  );

  /// PC'ye Ctrl+Alt+Del gönderir (ADR-0035). PC'de izin kapalıysa `permission_denied
  /// {reason: sas_not_allowed}`; 0.8.0 öncesi ajan `unknown_method` döner.
  Future<void> sendSas() => _c.request('screen.sendSas');

  /// Kareleri ayrıca `record` DataChannel'ından yollatır; izlenen cihazda "kaydediliyor"
  /// görünür (ADR-0096). Gösterilemezse `unavailable {reason: no_indicator}`.
  Future<void> record(bool active) =>
      _c.request('screen.record', {'active': active});

  /// İmlecin yerini [ScreenCursor] olaylarıyla ister ya da bırakır (ADR-0115). 7.8.1 öncesi
  /// ajan `unknown_method` döner.
  Future<void> cursor(bool active) =>
      _c.request('screen.cursor', {'active': active});

  Future<void> stop() => _c.request('screen.stop');
}
