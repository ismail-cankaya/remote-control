// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'rc_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class RcLocalizationsTr extends RcLocalizations {
  RcLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get appTitle => 'Uzaktan Kontrol';

  @override
  String get devicesTitle => 'Cihazlar';

  @override
  String get devicesEmpty => 'Henüz eşleşmiş cihaz yok';

  @override
  String get pairedSection => 'Eşleşmiş cihazlar';

  @override
  String get discoveredSection => 'Ağda bulunanlar';

  @override
  String get addDevice => 'Cihaz ekle';

  @override
  String get hostLabel => 'Adres (IP)';

  @override
  String get portLabel => 'Port';

  @override
  String get codeLabel => 'Eşleştirme kodu';

  @override
  String get codeHint => 'PC\'deki \"Bu cihaz\" ekranında görünen 6 haneli kod';

  @override
  String get connect => 'Bağlan';

  @override
  String get scanQr => 'QR kodu tara';

  @override
  String get hostRequired => 'Adres gerekli';

  @override
  String get portInvalid => 'Port 1–65535 arasında olmalı';

  @override
  String get codeInvalid => 'Kod 6 haneli olmalı';

  @override
  String get sasTitle => 'Doğrulama kodu';

  @override
  String get sasBody =>
      'Bu kod PC ekranındaki kodla aynıysa onaylayın. Farklıysa iptal edin — bağlantıda araya giren biri olabilir.';

  @override
  String get sasMatch => 'Kodlar aynı';

  @override
  String get cancel => 'İptal';

  @override
  String get waitingForPc => 'PC\'de onay bekleniyor…';

  @override
  String get deviceName => 'Cihaz adı';

  @override
  String get osVersion => 'İşletim sistemi';

  @override
  String get appVersion => 'Uygulama sürümü';

  @override
  String get address => 'Adres';

  @override
  String get retry => 'Tekrar dene';

  @override
  String get removeDevice => 'Cihazı kaldır';

  @override
  String get errUnreachable => 'Cihaza ulaşılamadı';

  @override
  String get errIdentityChanged =>
      'Cihazın kimliği değişti — güvenlik için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.';

  @override
  String get errRevoked => 'Bu cihazla eşleştirme iptal edilmiş';

  @override
  String get errCommitment =>
      'Güvenlik doğrulaması başarısız oldu; bağlantıda araya giren biri olabilir';

  @override
  String get errRejected => 'Eşleştirme reddedildi veya kodun süresi doldu';

  @override
  String get errBusy => 'Cihaz şu an başka bir eşleştirmeyle meşgul';

  @override
  String get errTimeout => 'Cihaz yanıt vermedi';

  @override
  String get errClosed => 'Bağlantı koptu';

  @override
  String get errInvalidQr => 'Geçersiz QR kodu';

  @override
  String get errUnexpected => 'Beklenmeyen bir hata oluştu';

  @override
  String errWrongCode(int remaining) {
    return 'Kod yanlış. Kalan deneme: $remaining';
  }

  @override
  String get thisDeviceTitle => 'Bu cihaz';

  @override
  String get pairNewDevice => 'Yeni cihaz eşleştir';

  @override
  String get pairingInstructions =>
      'Telefonda \"Cihaz ekle\" ekranından QR kodu tarayın veya bu bilgisayarın IP adresiyle birlikte aşağıdaki kodu girin.';

  @override
  String get stopPairing => 'Eşleştirmeyi durdur';

  @override
  String get sasApproveTitle => 'Telefondaki kod ile aynı mı?';

  @override
  String get approve => 'Onayla';

  @override
  String get reject => 'Reddet';

  @override
  String get revokeAccess => 'İptal et';

  @override
  String get back => 'Vazgeç';

  @override
  String get serviceUnavailable =>
      'Servis çalışmıyor veya bu kullanıcının yetkisi yok';

  @override
  String get serviceRetry => 'Yeniden dene';

  @override
  String get pairingFailed => 'Eşleştirme tamamlanamadı';

  @override
  String get noPairedClients => 'Bu bilgisayara eşleşmiş cihaz yok';

  @override
  String get pairingExpired => 'Kodun süresi doldu';

  @override
  String timeLeft(String time) {
    return 'Kalan süre: $time';
  }

  @override
  String sasApproveBody(String clientName) {
    return '$clientName bağlanmak istiyor. Telefonda görünen kod bununla aynıysa onaylayın; farklıysa reddedin.';
  }

  @override
  String revokeConfirm(String name) {
    return '$name cihazının erişimi iptal edilsin mi? Yeniden bağlanmak için tekrar eşleştirilmesi gerekir.';
  }

  @override
  String pairingCompleted(String name) {
    return '$name eşleştirildi';
  }

  @override
  String lastSeen(String time) {
    return 'Son görülme: $time';
  }
}
