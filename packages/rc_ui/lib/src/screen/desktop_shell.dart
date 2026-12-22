import 'package:flutter_riverpod/flutter_riverpod.dart';

/// [DesktopShell.exportLogs] sonucu; `cancelled`: kullanıcı Windows onayını vermedi.
enum LogExportResult { done, cancelled, failed, unavailable }

/// [DesktopShell.installPadDriver] sonucu; `cancelled`: Windows onayı verilmedi.
enum PadSetupResult {
  done,
  restart,
  cancelled,
  offline,
  untrusted,
  installer,
  busy,
  failed,
}

/// Bu PC'deki oyun kolu sürücüsünün durumu (`rc-service gamepad-driver-status`, ADR-0044).
class PadSetupStatus {
  const PadSetupStatus({
    this.installed = false,
    this.restart = false,
    this.running = false,
    this.downloadPercent,
  });

  factory PadSetupStatus.fromJson(Map<Object?, Object?> m) => PadSetupStatus(
    installed: m['installed'] == true,
    restart: m['restart'] == true,
    running: m['running'] == true,
    downloadPercent: switch ((m['step'], m['percent'])) {
      ('download', final int p) => p,
      _ => null,
    },
  );

  final bool installed;

  /// Kuruldu ama PC henüz yeniden başlatılmadı.
  final bool restart;

  /// Kurulum şu an sürüyor.
  final bool running;

  /// [running] iken indirme yüzdesi; indirme bittiyse null.
  final int? downloadPercent;
}

/// Masaüstü uygulamasının pencere ve klavye yetenekleri (ADR-0035): düşük seviyeli klavye
/// yakalama ve kenarlıksız tam ekran. Telefonda yoktur.
abstract class DesktopShell {
  /// [codes] (`kScanCodes` anahtarları) için yakalamayı başlatır; kurulamazsa false.
  Future<bool> startCapture(Iterable<int> codes);

  /// Yakalamayı bitirir; tamamlanınca tuşlar yine bu PC'de çalışır.
  Future<void> stopCapture();

  /// Yakalanan tuşlar; `code` bir `kScanCodes` anahtarıdır.
  Stream<({int code, bool down})> get keys;

  /// Pencere ön plandan çıktı ya da giriş masaüstü değişti (UAC, kilit ekranı); yakalama
  /// yerel tarafta bitmiştir.
  Stream<void> get deactivated;

  /// Pencereyi bulunduğu monitöre kenarlıksız yayar ya da eski haline döndürür.
  Future<void> setFullscreen(bool on);

  /// Günlük dışa aktarılabilir mi: hizmet programı kurulu uygulamanın yanında mı?
  Future<bool> canExportLogs();

  /// Arka plan hizmetinin günlüklerini yeni [path] zip dosyasına kopyalar (ADR-0036 §8).
  /// Windows yönetici onayı sorar; yanıt gelene kadar bekler.
  Future<LogExportResult> exportLogs(String path);

  /// Oyun kolu sürücüsünün durumu; hizmet programı uygulamanın yanında değilse null.
  Future<PadSetupStatus?> padDriverStatus();

  /// Sürücüyü indirip kurar. Windows yönetici onayı sorar; bitene kadar bekler.
  Future<PadSetupResult> installPadDriver();

  /// Dosyayı Gezgin'de seçili gösterir.
  Future<void> showInFolder(String path);
}

/// Masaüstü uygulaması override eder; null ise (telefon) yakalama ve tam ekran pencere yoktur.
final desktopShellProvider = Provider<DesktopShell?>((_) => null);
