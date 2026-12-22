import 'package:flutter_riverpod/flutter_riverpod.dart';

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
}

/// Masaüstü uygulaması override eder; null ise (telefon) yakalama ve tam ekran pencere yoktur.
final desktopShellProvider = Provider<DesktopShell?>((_) => null);
