import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'rc_localizations_tr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of RcLocalizations
/// returned by `RcLocalizations.of(context)`.
///
/// Applications need to include `RcLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/rc_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: RcLocalizations.localizationsDelegates,
///   supportedLocales: RcLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the RcLocalizations.supportedLocales
/// property.
abstract class RcLocalizations {
  RcLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static RcLocalizations of(BuildContext context) {
    return Localizations.of<RcLocalizations>(context, RcLocalizations)!;
  }

  static const LocalizationsDelegate<RcLocalizations> delegate =
      _RcLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('tr')];

  /// Uygulama ve pencere başlığı
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan Kontrol'**
  String get appTitle;

  /// Cihaz listesi ekranının başlığı
  ///
  /// In tr, this message translates to:
  /// **'Cihazlar'**
  String get devicesTitle;

  /// Hiç eşleşmiş cihaz yokken gösterilen metin
  ///
  /// In tr, this message translates to:
  /// **'Henüz eşleşmiş cihaz yok'**
  String get devicesEmpty;

  /// Cihazlar ekranında eşleşmiş cihazlar bölümü
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş cihazlar'**
  String get pairedSection;

  /// Yerel ağda mDNS ile bulunan, henüz eşleşmemiş cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Ağda bulunanlar'**
  String get discoveredSection;

  /// Yeni cihaz ekleme düğmesi ve ekran başlığı
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ekle'**
  String get addDevice;

  /// Elle eklemede adres alanı
  ///
  /// In tr, this message translates to:
  /// **'Adres (IP)'**
  String get hostLabel;

  /// Elle eklemede port alanı
  ///
  /// In tr, this message translates to:
  /// **'Port'**
  String get portLabel;

  /// PC'de gösterilen 6 haneli kod alanı
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme kodu'**
  String get codeLabel;

  /// Kod alanı açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'deki \"Bu cihaz\" ekranında görünen 6 haneli kod'**
  String get codeHint;

  /// Elle eşleştirmeyi başlatan düğme
  ///
  /// In tr, this message translates to:
  /// **'Bağlan'**
  String get connect;

  /// QR ile eşleştirme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'QR kodu tara'**
  String get scanQr;

  /// Adres boşken doğrulama hatası
  ///
  /// In tr, this message translates to:
  /// **'Adres gerekli'**
  String get hostRequired;

  /// Port doğrulama hatası
  ///
  /// In tr, this message translates to:
  /// **'Port 1–65535 arasında olmalı'**
  String get portInvalid;

  /// Kod doğrulama hatası
  ///
  /// In tr, this message translates to:
  /// **'Kod 6 haneli olmalı'**
  String get codeInvalid;

  /// SAS penceresi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Doğrulama kodu'**
  String get sasTitle;

  /// SAS açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Bu kod PC ekranındaki kodla aynıysa onaylayın. Farklıysa iptal edin — bağlantıda araya giren biri olabilir.'**
  String get sasBody;

  /// SAS onay düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Kodlar aynı'**
  String get sasMatch;

  /// Genel iptal düğmesi
  ///
  /// In tr, this message translates to:
  /// **'İptal'**
  String get cancel;

  /// Kumanda SAS'ı onayladıktan sonra PC onayı beklenirken
  ///
  /// In tr, this message translates to:
  /// **'PC\'de onay bekleniyor…'**
  String get waitingForPc;

  /// Ayrıntı ekranı alanı
  ///
  /// In tr, this message translates to:
  /// **'Cihaz adı'**
  String get deviceName;

  /// Ayrıntı ekranı alanı
  ///
  /// In tr, this message translates to:
  /// **'İşletim sistemi'**
  String get osVersion;

  /// Ayrıntı ekranı alanı
  ///
  /// In tr, this message translates to:
  /// **'Uygulama sürümü'**
  String get appVersion;

  /// Ayrıntı ekranı alanı
  ///
  /// In tr, this message translates to:
  /// **'Adres'**
  String get address;

  /// Hata sonrası yeniden deneme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Tekrar dene'**
  String get retry;

  /// Eşleşmiş cihazı listeden silme
  ///
  /// In tr, this message translates to:
  /// **'Cihazı kaldır'**
  String get removeDevice;

  /// Ajan kapalı/ağ yok
  ///
  /// In tr, this message translates to:
  /// **'Cihaza ulaşılamadı'**
  String get errUnreachable;

  /// Sertifika parmak izi sabitlenenle uyuşmadı
  ///
  /// In tr, this message translates to:
  /// **'Cihazın kimliği değişti — güvenlik için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.'**
  String get errIdentityChanged;

  /// Ajan token'ı reddetti
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazla eşleştirme iptal edilmiş'**
  String get errRevoked;

  /// SAS taahhüdü uyuşmadı
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik doğrulaması başarısız oldu; bağlantıda araya giren biri olabilir'**
  String get errCommitment;

  /// unauthorized (kalan deneme yok)
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme reddedildi veya kodun süresi doldu'**
  String get errRejected;

  /// unavailable
  ///
  /// In tr, this message translates to:
  /// **'Cihaz şu an başka bir eşleştirmeyle meşgul'**
  String get errBusy;

  /// İstek zaman aşımı
  ///
  /// In tr, this message translates to:
  /// **'Cihaz yanıt vermedi'**
  String get errTimeout;

  /// Bağlantı beklenmedik şekilde kapandı
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu'**
  String get errClosed;

  /// QR içeriği eşleştirme URI'si değil
  ///
  /// In tr, this message translates to:
  /// **'Geçersiz QR kodu'**
  String get errInvalidQr;

  /// Diğer hatalar
  ///
  /// In tr, this message translates to:
  /// **'Beklenmeyen bir hata oluştu'**
  String get errUnexpected;

  /// Yanlış kod; kalan deneme hakkı
  ///
  /// In tr, this message translates to:
  /// **'Kod yanlış. Kalan deneme: {remaining}'**
  String errWrongCode(int remaining);

  /// Masaüstü: bu bilgisayarın ajan yönetimi ekranı
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz'**
  String get thisDeviceTitle;

  /// Eşleştirme oturumu başlatma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yeni cihaz eşleştir'**
  String get pairNewDevice;

  /// Eşleştirme kartı açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Telefonda \"Cihaz ekle\" ekranından QR kodu tarayın veya bu bilgisayarın IP adresiyle birlikte aşağıdaki kodu girin.'**
  String get pairingInstructions;

  /// Eşleştirme oturumunu iptal eder
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirmeyi durdur'**
  String get stopPairing;

  /// PC tarafında SAS onayı penceresi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Telefondaki kod ile aynı mı?'**
  String get sasApproveTitle;

  /// Onay düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Onayla'**
  String get approve;

  /// Ret düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Reddet'**
  String get reject;

  /// Eşleşmiş kumandanın erişimini iptal etme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'İptal et'**
  String get revokeAccess;

  /// Onay penceresinde vazgeçme
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get back;

  /// Yerel yönetim kanalına bağlanılamadı
  ///
  /// In tr, this message translates to:
  /// **'Servis çalışmıyor veya bu kullanıcının yetkisi yok'**
  String get serviceUnavailable;

  /// Servise yeniden bağlanma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yeniden dene'**
  String get serviceRetry;

  /// admin.pairing.failed olayı
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme tamamlanamadı'**
  String get pairingFailed;

  /// Eşleşmiş kumanda yokken
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayara eşleşmiş cihaz yok'**
  String get noPairedClients;

  /// Eşleştirme oturumu süresi bitti
  ///
  /// In tr, this message translates to:
  /// **'Kodun süresi doldu'**
  String get pairingExpired;

  /// Eşleştirme kodunun kalan süresi (d:ss)
  ///
  /// In tr, this message translates to:
  /// **'Kalan süre: {time}'**
  String timeLeft(String time);

  /// PC SAS onay açıklaması
  ///
  /// In tr, this message translates to:
  /// **'{clientName} bağlanmak istiyor. Telefonda görünen kod bununla aynıysa onaylayın; farklıysa reddedin.'**
  String sasApproveBody(String clientName);

  /// Erişim iptali onayı
  ///
  /// In tr, this message translates to:
  /// **'{name} cihazının erişimi iptal edilsin mi? Yeniden bağlanmak için tekrar eşleştirilmesi gerekir.'**
  String revokeConfirm(String name);

  /// admin.pairing.completed olayı
  ///
  /// In tr, this message translates to:
  /// **'{name} eşleştirildi'**
  String pairingCompleted(String name);

  /// Eşleşmiş kumandanın son bağlantı zamanı
  ///
  /// In tr, this message translates to:
  /// **'Son görülme: {time}'**
  String lastSeen(String time);
}

class _RcLocalizationsDelegate extends LocalizationsDelegate<RcLocalizations> {
  const _RcLocalizationsDelegate();

  @override
  Future<RcLocalizations> load(Locale locale) {
    return SynchronousFuture<RcLocalizations>(lookupRcLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_RcLocalizationsDelegate old) => false;
}

RcLocalizations lookupRcLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'tr':
      return RcLocalizationsTr();
  }

  throw FlutterError(
    'RcLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
