import 'errors.dart';
import 'pc_models.dart' show asObject;

/// Yayın kalitesi (protocol/README.md §5.10): low 2, medium 4, high 8 Mbit/sn.
enum ScreenQuality { low, medium, high }

/// Yönetici kontrolü onay yöntemi (PC'de seçilir, ADR-0028).
enum ElevationMethod {
  password,
  prompt;

  /// Bilinmeyen değer `password` sayılır.
  static ElevationMethod parse(Object? v) =>
      v == 'prompt' ? ElevationMethod.prompt : ElevationMethod.password;
}

/// `screen.elevationRequired` nedeni.
/// `adminSession`: "yönetici olarak bağlan" (ADR-0029) — onaydan sonra PC'deki gösterge kapanır.
enum ElevationReason { secureDesktop, elevatedWindow, adminSession, other }

/// PC'deki bir monitör; `x, y, width, height` sanal masaüstü pikseli.
class MonitorInfo {
  const MonitorInfo({
    required this.index,
    required this.name,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.primary,
  });
  final int index;
  final String name;
  final int x, y, width, height;
  final bool primary;

  factory MonitorInfo.fromJson(Object? json) {
    if (asObject(json, 'monitör')
        case {
              'index': final int index,
              'x': final int x,
              'y': final int y,
              'width': final int width,
              'height': final int height,
              'primary': final bool primary,
            } &&
            final m) {
      return MonitorInfo(
        index: index,
        name: m['name'] is String ? m['name']! as String : '',
        x: x,
        y: y,
        width: width,
        height: height,
        primary: primary,
      );
    }
    throw const RcProtocolMismatchException('monitör alanları eksik');
  }
}

/// `screen.start` sonucu: ajanın WebRTC teklifi.
class ScreenOffer {
  const ScreenOffer({
    required this.sdp,
    required this.encoder,
    required this.width,
    required this.height,
    required this.fps,
  });
  final String sdp;
  final String encoder;
  final int width, height, fps;

  factory ScreenOffer.fromJson(Object? json) {
    if (asObject(json, 'screen.start') case {
      'sdp': final String sdp,
      'encoder': final String encoder,
      'width': final int width,
      'height': final int height,
      'fps': final int fps,
    }) {
      return ScreenOffer(
        sdp: sdp,
        encoder: encoder,
        width: width,
        height: height,
        fps: fps,
      );
    }
    throw const RcProtocolMismatchException('screen.start alanları eksik');
  }
}

/// `screen.configure` sonucu.
class ScreenConfig {
  const ScreenConfig({
    required this.encoder,
    required this.width,
    required this.height,
  });
  final String encoder;
  final int width, height;

  factory ScreenConfig.fromJson(Object? json) {
    if (asObject(json, 'screen.configure') case {
      'encoder': final String encoder,
      'width': final int width,
      'height': final int height,
    }) {
      return ScreenConfig(encoder: encoder, width: width, height: height);
    }
    throw const RcProtocolMismatchException('screen.configure alanları eksik');
  }
}

/// Ekran yayını olayları (§5.10).
sealed class ScreenEvent {
  const ScreenEvent();

  /// `screen.*` olayı değilse null.
  static ScreenEvent? tryParse(String event, Map<String, Object?> data) =>
      switch (event) {
        'screen.stopped' => ScreenStopped(
          data['reason'] is String ? data['reason']! as String : 'error',
        ),
        'screen.desktopChanged' => ScreenDesktopChanged(data['secure'] == true),
        'screen.elevationRequired' => ScreenElevationRequired(
          switch (data['reason']) {
            'secure_desktop' => ElevationReason.secureDesktop,
            'elevated_window' => ElevationReason.elevatedWindow,
            'admin_session' => ElevationReason.adminSession,
            _ => ElevationReason.other,
          },
          ElevationMethod.parse(data['method']),
        ),
        'screen.elevated' => const ScreenElevated(),
        'screen.consentPending' => ScreenConsentPending(data['auto'] == true),
        'screen.resized' => switch (data) {
          {'width': final int w, 'height': final int h} => ScreenResized(w, h),
          _ => null,
        },
        'screen.cursor' => switch (data) {
          {'monitor': final int m, 'x': final num x, 'y': final num y} =>
            ScreenCursor(m, x.toDouble(), y.toDouble()),
          _ => null,
        },
        _ => null,
      };
}

/// Bilgisayarın imleci [monitor] ekranında, o ekrana göre 0–1 arası [x], [y] noktasında
/// (ADR-0115).
final class ScreenCursor extends ScreenEvent {
  const ScreenCursor(this.monitor, this.x, this.y);
  final int monitor;
  final double x, y;
}

/// Yayın bitti: `client`, `connection`, `ice`, `session_change`, `helper_exit`, `error`,
/// `projection_revoked` (Android: telefonda paylaşım durduruldu).
final class ScreenStopped extends ScreenEvent {
  const ScreenStopped(this.reason);
  final String reason;
}

/// Giriş masaüstü değişti (UAC, kilit ekranı).
final class ScreenDesktopChanged extends ScreenEvent {
  const ScreenDesktopChanged(this.secure);
  final bool secure;
}

/// Yönetici onayı gerekli.
final class ScreenElevationRequired extends ScreenEvent {
  const ScreenElevationRequired(this.reason, this.method);
  final ElevationReason reason;
  final ElevationMethod method;
}

/// Yönetici kontrolü onaylandı.
final class ScreenElevated extends ScreenEvent {
  const ScreenElevated();
}

/// Android: telefonda ekran kaydı onayı bekleniyor; [auto] ise otomatik onay açık (ADR-0031).
final class ScreenConsentPending extends ScreenEvent {
  const ScreenConsentPending(this.auto);
  final bool auto;
}

/// Android: telefon döndü; yayın boyutu artık [width]×[height].
final class ScreenResized extends ScreenEvent {
  const ScreenResized(this.width, this.height);
  final int width, height;
}

/// Ajan ayarları (`admin.settings.*`).
class AgentSettings {
  const AgentSettings({
    required this.elevationMethod,
    this.allowHiddenIndicator = false,
    this.allowSas = false,
    this.allowClipboard,
    this.allowAudio,
    this.allowDirectCall,
    this.allowBluetooth,
    this.deviceId,
    this.port,
    this.appVersion,
    this.elevationIdleMinutes,
    this.strictMode,
    this.language,
  });
  final ElevationMethod elevationMethod;

  /// Yönetici onaylı yayında "ekran izleniyor" göstergesi gizlenebilir (ADR-0029);
  /// alanı bilmeyen eski ajanda false.
  final bool allowHiddenIndicator;

  /// Kumanda uzaktan Ctrl+Alt+Del gönderebilir (ADR-0035); eski ajanda false.
  final bool allowSas;

  /// Pano paylaşımı açık mı (ADR-0038); Faz 11 öncesi ajanda null (satır gösterilmez).
  final bool? allowClipboard;

  /// Bilgisayarın sesi sormadan dinlenebilir (ADR-0047); 1.6.0 öncesi ajanda null.
  final bool? allowAudio;

  /// Yönetici Modu açıkken istenen görüşme sorulmadan başlar (ADR-0116); 7.9 öncesi ajanda null.
  final bool? allowDirectCall;

  /// Bluetooth'tan bağlanılabilir (ADR-0042); 1.15.1 öncesi ajanda null.
  final bool? allowBluetooth;

  /// Bu ajanın kimliği; eski ajanda null.
  final String? deviceId;

  /// Dinlenen dış kanal portu ve ajanın sürümü; 0.9.0 öncesi ajanda null.
  final int? port;
  final String? appVersion;

  /// Yönetici Modu işlem yapılmadan bu kadar dakika açık kalır; 3.0 öncesi ajanda null.
  final int? elevationIdleMinutes;

  /// Uzaktan her işlem Yönetici Modu ister (ADR-0065); 3.2 öncesi ajanda null.
  final bool? strictMode;

  /// Ajanın bu bilgisayarda gösterdiği yazıların dili (ADR-0093); 5.12 öncesi ajanda null.
  final String? language;

  factory AgentSettings.fromJson(Object? json) {
    final m = asObject(json, 'admin.settings');
    return AgentSettings(
      elevationMethod: ElevationMethod.parse(m['elevationMethod']),
      allowHiddenIndicator: m['allowHiddenIndicator'] == true,
      allowSas: m['allowSas'] == true,
      allowClipboard: switch (m['allowClipboard']) {
        final bool v => v,
        _ => null,
      },
      allowAudio: switch (m['allowAudio']) {
        final bool v => v,
        _ => null,
      },
      allowDirectCall: switch (m['allowDirectCall']) {
        final bool v => v,
        _ => null,
      },
      allowBluetooth: switch (m['allowBluetooth']) {
        final bool v => v,
        _ => null,
      },
      deviceId: switch (m['deviceId']) {
        final String id when id.isNotEmpty => id,
        _ => null,
      },
      port: switch (m['port']) {
        final int p when p > 0 && p < 65536 => p,
        _ => null,
      },
      appVersion: switch (m['appVersion']) {
        final String v when v.isNotEmpty => v,
        _ => null,
      },
      strictMode: switch (m['strictMode']) {
        final bool v => v,
        _ => null,
      },
      language: switch (m['language']) {
        final String v when v.isNotEmpty => v,
        _ => null,
      },
      elevationIdleMinutes: switch (m['elevationIdleMinutes']) {
        final int v when v > 0 => v,
        _ => null,
      },
    );
  }
}
