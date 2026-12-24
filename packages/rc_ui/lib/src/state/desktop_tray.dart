import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Windows'un bildirim alanındaki (saat yanı) simge ve uyarılar (ADR-0039 §3, §7). Telefonda
/// yoktur.
abstract class DesktopTray {
  /// true: simge görünür ve pencereyi kapatmak uygulamayı gizler. false: pencereyi kapatmak
  /// uygulamayı bitirir; gizli açılmışsa pencere gösterilir.
  Future<void> setActive(bool on);

  /// Simgenin ipucunda ve menüsünde görünen satır (kalan süre); null: yok. [canAsk]: menüde
  /// "Ek süre iste" de görünür. [child]: menüdeki "Şimdi çocuk kullanıyor" işaretli mi; null:
  /// görünmez.
  Future<void> setStatus(String? text, {bool canAsk = false, bool? child});

  /// Menüde "Şimdi çocuk kullanıyor" seçildi; işaretliyse pencere de öne gelir.
  Stream<void> get childRequests;

  /// Menüdeki kalan süre satırı seçildi; pencere de öne gelir.
  Stream<void> get statusRequests;

  /// Menüden ek süre istendi.
  Stream<void> get askRequests;

  /// Windows uyarısı; Rahatsız Etmeyin açıkken çıkmaz. Uyarıya dokununca pencere öne gelir ve
  /// [clicks] [tag]'i verir.
  Future<void> notify({
    required String title,
    required String body,
    required String tag,
  });

  /// Son uyarı [tag]'inse kaldırır (ör. biten arama).
  Future<void> clear(String tag);

  Stream<String> get clicks;

  /// Mesaj bildirimine tıklandı; hangi konuşma olduğunu [takeChat] verir.
  Stream<void> get chatRequests;

  /// İstenen konuşmanın kumandası, bir kez; null: istek yok.
  Future<String?> takeChat();

  /// Kabul edilen bir görüşme için açıldı; biletini [takeCall] verir (ADR-0067).
  Stream<void> get callRequests;

  /// Görüşmenin bileti, bir kez; null: istek yok.
  Future<String?> takeCall();

  /// Pencere kapatılıp saat yanına indi.
  Stream<void> get hidden;

  /// Windows açılınca gizli başlasın mı.
  Future<bool> autoStart();
  Future<void> setAutoStart(bool on);
}

/// Masaüstü uygulaması override eder; null ise (telefon) bildirim yansıtma yoktur.
final desktopTrayProvider = Provider<DesktopTray?>((_) => null);
