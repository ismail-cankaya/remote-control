import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'rc_localizations_en.dart';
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
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('tr'),
  ];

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
  /// **'IP adresi'**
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
  /// **'PC\'de \"Ayarlar → Bu cihaz\" altında görünen 6 haneli kod'**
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
  /// **'Port 1 ile 65535 arasında olmalı'**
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
  /// **'Kod PC ekranındakiyle aynıysa onaylayın. Değilse iptal edin, araya biri girmiş olabilir.'**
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
  /// **'Cihaza ulaşılamadı. Açık olduğuna ve aynı ağda ya da VPN\'de bulunduğuna bakın.'**
  String get errUnreachable;

  /// Sertifika parmak izi sabitlenenle uyuşmadı
  ///
  /// In tr, this message translates to:
  /// **'Cihazın kimliği değiştiği için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.'**
  String get errIdentityChanged;

  /// Ajan token'ı reddetti
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazla eşleşme iptal edilmiş. Cihazı kaldırıp yeniden eşleştirin.'**
  String get errRevoked;

  /// SAS taahhüdü uyuşmadı
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik kontrolü başarısız oldu, araya biri girmiş olabilir. Güvendiğiniz bir ağda yeniden eşleştirin.'**
  String get errCommitment;

  /// unauthorized (kalan deneme yok)
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme reddedildi ya da kodun süresi doldu. Cihazda yeni bir kod oluşturup yeniden deneyin.'**
  String get errRejected;

  /// unavailable (eşleştirme sırasında)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz şu an başka bir eşleştirmeyle meşgul. Biraz bekleyip yeniden deneyin.'**
  String get errBusy;

  /// İstek zaman aşımı
  ///
  /// In tr, this message translates to:
  /// **'Cihaz zamanında yanıt vermedi. Bağlantınızı denetleyip yeniden deneyin.'**
  String get errTimeout;

  /// Bağlantı beklenmedik şekilde kapandı
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu. Yeniden bağlanmayı deneyin.'**
  String get errClosed;

  /// QR içeriği eşleştirme URI'si değil
  ///
  /// In tr, this message translates to:
  /// **'Geçersiz QR kodu. Cihazın eşleştirme ekranındaki kodu okutun.'**
  String get errInvalidQr;

  /// Diğer hatalar
  ///
  /// In tr, this message translates to:
  /// **'Bir hata oluştu. Yeniden deneyin, düzelmezse uygulamayı yeniden başlatın.'**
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
  /// **'Telefonda \"Cihaz ekle\"ye dokunup QR kodu tarayın. İsterseniz IP adresini ve aşağıdaki kodu elle girin.'**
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
  /// **'Arka plan servisine bağlanılamadı. PC\'yi yeniden başlatın, düzelmezse uygulamayı yeniden kurun.'**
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
  /// **'Eşleşmiş kumanda yok'**
  String get noPairedClients;

  /// Eşleştirme oturumu süresi bitti
  ///
  /// In tr, this message translates to:
  /// **'Kodun süresi doldu'**
  String get pairingExpired;

  /// Eşleştirme kodunun kalan süresi (d:ss)
  ///
  /// In tr, this message translates to:
  /// **'Kod {time} geçerli'**
  String pairingCodeValid(String time);

  /// PC SAS onay açıklaması
  ///
  /// In tr, this message translates to:
  /// **'{clientName} bağlanmak istiyor. Kodlar aynıysa onaylayın, değilse reddedin.'**
  String sasApproveBody(String clientName);

  /// Erişim iptali onayı
  ///
  /// In tr, this message translates to:
  /// **'{name} cihazının erişimi iptal edilsin mi? Yeniden bağlanmak için eşleştirmeniz gerekir.'**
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

  /// Cihaz panelinin işlemler sekmesi
  ///
  /// In tr, this message translates to:
  /// **'İşlemler'**
  String get panelProcessesTab;

  /// Güç eylemleri bölümü
  ///
  /// In tr, this message translates to:
  /// **'Güç'**
  String get powerSection;

  /// Bilgisayarı kapatma eylemi
  ///
  /// In tr, this message translates to:
  /// **'Kapat'**
  String get actionShutdown;

  /// Bilgisayarı yeniden başlatma eylemi
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başlat'**
  String get actionRestart;

  /// Uyku moduna alma eylemi
  ///
  /// In tr, this message translates to:
  /// **'Uyku'**
  String get actionSleep;

  /// Hazırda bekletme eylemi
  ///
  /// In tr, this message translates to:
  /// **'Hazırda beklet'**
  String get actionHibernate;

  /// Kullanıcı oturumunu kapatma eylemi
  ///
  /// In tr, this message translates to:
  /// **'Oturumu kapat'**
  String get actionLogoff;

  /// Bilgisayarı kilitleme eylemi
  ///
  /// In tr, this message translates to:
  /// **'Kilitle'**
  String get actionLock;

  /// Eylem kullanıcı oturumu gerektiriyor ve oturum yok
  ///
  /// In tr, this message translates to:
  /// **'Oturum açık değil'**
  String get capNoSession;

  /// Eylem bu cihazda desteklenmiyor
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayarda kullanılamıyor'**
  String get capUnsupported;

  /// Kapatma onay penceresi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar kapatılsın mı?'**
  String get confirmShutdownTitle;

  /// Yeniden başlatma onay penceresi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar yeniden başlatılsın mı?'**
  String get confirmRestartTitle;

  /// Gecikmesiz kapatma seçeneği
  ///
  /// In tr, this message translates to:
  /// **'Hemen'**
  String get delayNow;

  /// 30 saniye gecikmeli seçenek
  ///
  /// In tr, this message translates to:
  /// **'30 sn sonra'**
  String get delay30s;

  /// 1 dakika gecikmeli seçenek
  ///
  /// In tr, this message translates to:
  /// **'1 dk sonra'**
  String get delay1m;

  /// 5 dakika gecikmeli seçenek
  ///
  /// In tr, this message translates to:
  /// **'5 dk sonra'**
  String get delay5m;

  /// Kaydedilmemiş işi olan uygulamaları beklemeden kapatma anahtarı
  ///
  /// In tr, this message translates to:
  /// **'Açık uygulamaları zorla kapat'**
  String get forceCloseApps;

  /// Zorla kapatma anahtarının açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilmemiş işler kaybolur. Seçmezseniz açık bir uygulama kapanmayı engelleyebilir.'**
  String get forceCloseAppsHint;

  /// Uyku onay başlığı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar uyutulsun mu?'**
  String get confirmSleepTitle;

  /// Hazırda bekletme onay başlığı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar hazırda bekletilsin mi?'**
  String get confirmHibernateTitle;

  /// Uyku/hazırda bekletme uyarısı (Wake-on-LAN yok)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı telefondan uyandıramazsınız. Açmak için başına gitmeniz gerekir.'**
  String get cannotWakeWarning;

  /// Oturumu kapatma onay başlığı
  ///
  /// In tr, this message translates to:
  /// **'Oturum kapatılsın mı?'**
  String get confirmLogoffTitle;

  /// Bekleyen kapatma bandı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar {time} saatinde kapanacak'**
  String pendingShutdown(String time);

  /// Bekleyen yeniden başlatma bandı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar {time} saatinde yeniden başlayacak'**
  String pendingRestart(String time);

  /// Bekleyen kapatmayı iptal etme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'İptal et'**
  String get cancelShutdown;

  /// Kapatma isteği kabul edildi
  ///
  /// In tr, this message translates to:
  /// **'Kapatma zamanlandı'**
  String get shutdownScheduled;

  /// Yeniden başlatma isteği kabul edildi
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başlatma zamanlandı'**
  String get restartScheduled;

  /// Bekleyen kapatma iptal edildi
  ///
  /// In tr, this message translates to:
  /// **'Kapatma iptal edildi'**
  String get shutdownCancelled;

  /// İptal isteğinde bekleyen kapatma yoktu
  ///
  /// In tr, this message translates to:
  /// **'İptal edilecek kapatma yok'**
  String get nothingToCancel;

  /// Uyku isteği kabul edildi
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar uyku moduna geçiyor'**
  String get sleepStarted;

  /// Hazırda bekletme isteği kabul edildi
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar hazırda bekletmeye geçiyor'**
  String get hibernateStarted;

  /// Oturumu kapatma isteği kabul edildi
  ///
  /// In tr, this message translates to:
  /// **'Oturum kapatılıyor'**
  String get logoffStarted;

  /// Kilitleme başarılı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar kilitlendi'**
  String get lockedDone;

  /// Ses denetimi bölümü
  ///
  /// In tr, this message translates to:
  /// **'Ses'**
  String get audioSection;

  /// Sessize alma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Sesi kapat'**
  String get muteAudio;

  /// Sesi açma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Sesi aç'**
  String get unmuteAudio;

  /// Önceki parça medya tuşu
  ///
  /// In tr, this message translates to:
  /// **'Önceki'**
  String get mediaPrevious;

  /// Oynat/duraklat medya tuşu
  ///
  /// In tr, this message translates to:
  /// **'Oynat/Duraklat'**
  String get mediaPlayPause;

  /// Sonraki parça medya tuşu
  ///
  /// In tr, this message translates to:
  /// **'Sonraki'**
  String get mediaNext;

  /// Durdur medya tuşu
  ///
  /// In tr, this message translates to:
  /// **'Durdur'**
  String get mediaStop;

  /// Sistem bilgisi bölümü
  ///
  /// In tr, this message translates to:
  /// **'Sistem'**
  String get systemSection;

  /// İşlemci kartı
  ///
  /// In tr, this message translates to:
  /// **'İşlemci'**
  String get cpuLabel;

  /// Bellek kartı
  ///
  /// In tr, this message translates to:
  /// **'Bellek'**
  String get memoryLabel;

  /// Bilgisayarın açık kaldığı süre
  ///
  /// In tr, this message translates to:
  /// **'Açık kalma süresi'**
  String get uptimeLabel;

  /// Pil kartı
  ///
  /// In tr, this message translates to:
  /// **'Pil'**
  String get batteryLabel;

  /// Ön plandaki pencere
  ///
  /// In tr, this message translates to:
  /// **'Etkin pencere'**
  String get activeWindowLabel;

  /// İşlemci çekirdek sayısı (sistem kartında yüzde ve modelle birleştirilir)
  ///
  /// In tr, this message translates to:
  /// **'{cores} çekirdek'**
  String cpuCores(int cores);

  /// Kullanılan / toplam
  ///
  /// In tr, this message translates to:
  /// **'{used} / {total}'**
  String usedOfTotal(String used, String total);

  /// Boş / toplam disk alanı
  ///
  /// In tr, this message translates to:
  /// **'{free} boş / {total}'**
  String freeOfTotal(String free, String total);

  /// Ağ alma/gönderme hızı
  ///
  /// In tr, this message translates to:
  /// **'↓ {rx}/sn · ↑ {tx}/sn'**
  String networkRates(String rx, String tx);

  /// Pil yüzdesi, şarj oluyor
  ///
  /// In tr, this message translates to:
  /// **'%{percent} · şarj oluyor'**
  String batteryCharging(int percent);

  /// Pil yüzdesi
  ///
  /// In tr, this message translates to:
  /// **'%{percent}'**
  String batteryLevel(int percent);

  /// Açık kalma süresi (gün)
  ///
  /// In tr, this message translates to:
  /// **'{days} gün {hours} sa'**
  String uptimeDays(int days, int hours);

  /// Açık kalma süresi (saat)
  ///
  /// In tr, this message translates to:
  /// **'{hours} sa {minutes} dk'**
  String uptimeHours(int hours, int minutes);

  /// Açık kalma süresi (dakika)
  ///
  /// In tr, this message translates to:
  /// **'{minutes} dk'**
  String uptimeMinutes(int minutes);

  /// Bağlantı kopunca panelin üstündeki şerit; n deneme sayısı
  ///
  /// In tr, this message translates to:
  /// **'Yeniden bağlanıyor… Deneme {n}'**
  String reconnectingAttempt(int n);

  /// Ekran yayını sırasında bağlantı koptu; yeniden bağlanınca yayın sürecek
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu, yeniden bağlanıyor…'**
  String get screenReconnecting;

  /// Kopmadan sonra yayın yeniden başlatılamadı
  ///
  /// In tr, this message translates to:
  /// **'Yayın kesildi'**
  String get screenInterrupted;

  /// Kesilen ekran yayınını aynı monitör ve kaliteyle yeniden başlatma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başlat'**
  String get screenRestart;

  /// Yeniden bağlanma beklemesini atlayıp hemen deneme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Şimdi dene'**
  String get retryNow;

  /// Kopan bağlantıyı yeniden kurma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yeniden bağlan'**
  String get reconnect;

  /// Cihazı kaldırma onayı
  ///
  /// In tr, this message translates to:
  /// **'{name} kaldırılsın mı? Yeniden kullanmak için eşleştirmeniz gerekir.'**
  String removeDeviceConfirm(String name);

  /// Kaldırma onay düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Kaldır'**
  String get removeAction;

  /// RcPairingException(protocol)
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme yarıda kaldı. Yeniden deneyin, düzelmezse iki uygulamayı da güncelleyin.'**
  String get errPairingFailed;

  /// unauthorized (eşleştirme dışında)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz bu kumandayı artık tanımıyor. Cihazı kaldırıp yeniden eşleştirin.'**
  String get errNotPaired;

  /// unsupported_version
  ///
  /// In tr, this message translates to:
  /// **'İki cihazdaki sürümler uyuşmuyor. İkisini de güncelleyin.'**
  String get errVersion;

  /// invalid_message / invalid_params / unknown_method
  ///
  /// In tr, this message translates to:
  /// **'Cihaz isteği anlamadı. İki uygulamayı da güncelleyin.'**
  String get errBadRequest;

  /// permission_denied (ajan açıklaması yoksa)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz buna izin vermedi. Gerekli izni cihazda verip yeniden deneyin.'**
  String get errPermission;

  /// not_found (ajan açıklaması yoksa)
  ///
  /// In tr, this message translates to:
  /// **'Cihazda bulunamadı, silinmiş ya da taşınmış olabilir. Listeyi yenileyin.'**
  String get errNotFound;

  /// conflict (ajan açıklaması yoksa)
  ///
  /// In tr, this message translates to:
  /// **'Aynı adla bir öğe var ya da başka bir işlem sürüyor. Biraz bekleyip yeniden deneyin.'**
  String get errConflict;

  /// unavailable (eşleştirme dışında)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz bunu şu an yapamıyor. Biraz sonra yeniden deneyin.'**
  String get errUnavailable;

  /// unavailable + no_session
  ///
  /// In tr, this message translates to:
  /// **'PC\'de oturum açık değil. Önce PC\'de oturum açın.'**
  String get errNoSession;

  /// internal (ajan açıklaması yoksa)
  ///
  /// In tr, this message translates to:
  /// **'Cihazda bir hata oluştu. Yeniden deneyin, düzelmezse cihazdaki uygulamayı yeniden başlatın.'**
  String get errInternal;

  /// Ajan yanıtı beklenen biçimde değil
  ///
  /// In tr, this message translates to:
  /// **'Cihazın yanıtı anlaşılamadı. İki uygulamayı da güncelleyin.'**
  String get errProtocol;

  /// Kumanda adı alanının açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Bağlandığınız cihazlarda bu adla görünürsünüz.'**
  String get clientNameHint;

  /// Kaydet düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get save;

  /// Listeyi yenileme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yenile'**
  String get refresh;

  /// İşlem arama alanı
  ///
  /// In tr, this message translates to:
  /// **'İşlem ara'**
  String get searchProcesses;

  /// İşlemleri işlemci kullanımına göre sırala
  ///
  /// In tr, this message translates to:
  /// **'İşlemci'**
  String get sortByCpu;

  /// İşlemleri bellek kullanımına göre sırala
  ///
  /// In tr, this message translates to:
  /// **'Bellek'**
  String get sortByMemory;

  /// Aramaya uyan işlem yok
  ///
  /// In tr, this message translates to:
  /// **'Eşleşen işlem yok'**
  String get noMatchingProcess;

  /// İşlem satırı: PID, işlemci yüzdesi, bellek
  ///
  /// In tr, this message translates to:
  /// **'PID {pid} · %{cpu} · {memory}'**
  String processDetail(int pid, String cpu, String memory);

  /// İşlemi sonlandırma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Sonlandır'**
  String get killProcess;

  /// İşlem sonlandırma onayı
  ///
  /// In tr, this message translates to:
  /// **'{name} sonlandırılsın mı?'**
  String confirmKillTitle(String name);

  /// İşlem sonlandırma uyarısı
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilmemiş işler kaybolabilir.'**
  String get confirmKillBody;

  /// İşlem sonlandırma başarılı
  ///
  /// In tr, this message translates to:
  /// **'İşlem sonlandırıldı'**
  String get processKilled;

  /// Panel sekmesi: dosya gezgini
  ///
  /// In tr, this message translates to:
  /// **'Dosyalar'**
  String get panelFilesTab;

  /// Yol çubuğunun ilk öğesi: sürücüler ve kısayollar
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayar'**
  String get filesRoots;

  /// Üst klasöre dön düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Üst klasör'**
  String get filesUp;

  /// Sıralama menüsü
  ///
  /// In tr, this message translates to:
  /// **'Sırala'**
  String get filesSort;

  /// Sıralama: ad
  ///
  /// In tr, this message translates to:
  /// **'Ada göre'**
  String get filesSortName;

  /// Sıralama: boyut (büyükten küçüğe)
  ///
  /// In tr, this message translates to:
  /// **'Boyuta göre'**
  String get filesSortSize;

  /// Sıralama: değişiklik tarihi (yeniden eskiye)
  ///
  /// In tr, this message translates to:
  /// **'Tarihe göre'**
  String get filesSortDate;

  /// Yeni klasör düğmesi ve penceresi
  ///
  /// In tr, this message translates to:
  /// **'Yeni klasör'**
  String get filesNewFolder;

  /// Yeni klasör onayı
  ///
  /// In tr, this message translates to:
  /// **'Oluştur'**
  String get filesCreate;

  /// Ad değiştirme eylemi
  ///
  /// In tr, this message translates to:
  /// **'Yeniden adlandır'**
  String get filesRename;

  /// Ad değiştirme onayı
  ///
  /// In tr, this message translates to:
  /// **'Kaydet'**
  String get filesSave;

  /// Silme eylemi
  ///
  /// In tr, this message translates to:
  /// **'Sil'**
  String get filesDelete;

  /// Dosya arama düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Ara'**
  String get filesSearch;

  /// Arama kutusu ipucu
  ///
  /// In tr, this message translates to:
  /// **'{folder} içinde ara'**
  String filesSearchIn(String folder);

  /// Henüz arama yapılmamışken açıklama
  ///
  /// In tr, this message translates to:
  /// **'Dosya adını ya da bir parçasını yazın.'**
  String get filesSearchHint;

  /// Arama sürerken
  ///
  /// In tr, this message translates to:
  /// **'Aranıyor… En çok 20 saniye sürer.'**
  String get filesSearching;

  /// Arama boş döndü
  ///
  /// In tr, this message translates to:
  /// **'Eşleşen dosya ya da klasör yok'**
  String get filesSearchNone;

  /// Arama sınırda, sonuç yok
  ///
  /// In tr, this message translates to:
  /// **'Aramanın süresi doldu, bir şey bulunamadı. Bir klasörün içinde arayın.'**
  String get filesSearchNoneSoFar;

  /// Arama sınırda, sonuç var
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla sonuç çıktı. Adın daha uzun bir parçasını yazın ya da bir klasörün içinde arayın.'**
  String get filesSearchMore;

  /// Arama sonucunun bulunduğu klasöre git
  ///
  /// In tr, this message translates to:
  /// **'Klasörünü aç'**
  String get filesOpenFolder;

  /// Klasör indirme eylemi
  ///
  /// In tr, this message translates to:
  /// **'Klasörü indir'**
  String get filesDownloadFolder;

  /// Klasör indirme: içerik okunuyor
  ///
  /// In tr, this message translates to:
  /// **'Dosyalar listeleniyor'**
  String get transferListing;

  /// Klasör indirmede inen dosya sayısı
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total} dosya'**
  String transferFolderFiles(int done, int total);

  /// Klasör indirmede okunamayan öğeler
  ///
  /// In tr, this message translates to:
  /// **'{count} öğe atlandı'**
  String transferFolderSkipped(int count);

  /// Klasör indirme: ajanın listesi kesik
  ///
  /// In tr, this message translates to:
  /// **'“{folder}” klasöründe çok fazla öğe var. Hiçbir şey indirilmedi.'**
  String transferFolderListCut(String folder);

  /// Klasör indirme sınırı
  ///
  /// In tr, this message translates to:
  /// **'Klasörde {max} dosyadan fazla var. Alt klasörleri ayrı ayrı indirin.'**
  String transferFolderTooBig(String max);

  /// İndirme eylemi
  ///
  /// In tr, this message translates to:
  /// **'İndir'**
  String get filesDownload;

  /// Ad alanı etiketi
  ///
  /// In tr, this message translates to:
  /// **'Ad'**
  String get filesName;

  /// Geçersiz ad: boş
  ///
  /// In tr, this message translates to:
  /// **'Ad boş olamaz'**
  String get filesNameEmpty;

  /// Geçersiz ad: yasak karakter
  ///
  /// In tr, this message translates to:
  /// **'Ad şu karakterleri içeremez: \\ / : * ? \" < > |'**
  String get filesNameInvalid;

  /// Geçersiz ad: sonda nokta/boşluk
  ///
  /// In tr, this message translates to:
  /// **'Ad nokta veya boşlukla bitemez'**
  String get filesNameTrailing;

  /// Tek öğe silme onayı
  ///
  /// In tr, this message translates to:
  /// **'“{name}” silinsin mi?'**
  String filesConfirmDeleteOne(String name);

  /// Çok öğe silme onayı
  ///
  /// In tr, this message translates to:
  /// **'{count} öğe silinsin mi?'**
  String filesConfirmDeleteMany(int count);

  /// Silme onayı açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Öğeler PC\'nin Geri Dönüşüm Kutusu\'na taşınır.'**
  String get filesDeleteToBin;

  /// Oturum yokken ikinci onay başlığı
  ///
  /// In tr, this message translates to:
  /// **'Kalıcı olarak silinecek'**
  String get filesPermanentTitle;

  /// Oturum yokken ikinci onay açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'de oturum açık olmadığı için Geri Dönüşüm Kutusu kullanılamıyor. Öğeler kalıcı olarak silinir, geri alamazsınız.'**
  String get filesPermanentBody;

  /// Kalıcı silme onay düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Kalıcı olarak sil'**
  String get filesPermanentAction;

  /// Silme başarılı
  ///
  /// In tr, this message translates to:
  /// **'Silindi'**
  String get filesDeleted;

  /// Kısmi silme hatası penceresi
  ///
  /// In tr, this message translates to:
  /// **'Bazı öğeler silinemedi'**
  String get filesDeleteFailedTitle;

  /// Bilgi penceresini kapatma
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get filesOk;

  /// Seçili öğe sayısı
  ///
  /// In tr, this message translates to:
  /// **'{count} seçili'**
  String filesSelected(int count);

  /// Seçili öğeleri silme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Seçilenleri sil'**
  String get filesDeleteSelected;

  /// Seçimden çıkma düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Seçimi kaldır'**
  String get filesClearSelection;

  /// Kesilmiş liste uyarısı
  ///
  /// In tr, this message translates to:
  /// **'Klasörde çok fazla öğe var. İlk 10.000 öğe gösteriliyor.'**
  String get filesTruncated;

  /// Boş klasör
  ///
  /// In tr, this message translates to:
  /// **'Klasör boş'**
  String get filesEmpty;

  /// Klasör oluşturma başarılı
  ///
  /// In tr, this message translates to:
  /// **'Klasör oluşturuldu'**
  String get filesFolderCreated;

  /// Ad değiştirme başarılı
  ///
  /// In tr, this message translates to:
  /// **'Ad değiştirildi'**
  String get filesRenamed;

  /// Sürücü boş alanı
  ///
  /// In tr, this message translates to:
  /// **'{free} boş / {total}'**
  String filesDriveSpace(String free, String total);

  /// Klasör listelenemedi: izin yok
  ///
  /// In tr, this message translates to:
  /// **'Bu klasöre erişim izni yok'**
  String get filesErrPermission;

  /// Klasör listelenemedi: yok
  ///
  /// In tr, this message translates to:
  /// **'Klasör bulunamadı'**
  String get filesErrNotFound;

  /// Silinemeyen öğe nedeni: izin
  ///
  /// In tr, this message translates to:
  /// **'Erişim izni yok'**
  String get filesCodePermission;

  /// Silinemeyen öğe nedeni: yok
  ///
  /// In tr, this message translates to:
  /// **'Bulunamadı'**
  String get filesCodeNotFound;

  /// Silinemeyen öğe nedeni: kullanılamıyor
  ///
  /// In tr, this message translates to:
  /// **'Şu an yapılamıyor'**
  String get filesCodeUnavailable;

  /// Silinemeyen öğe nedeni: diğer
  ///
  /// In tr, this message translates to:
  /// **'Silinemedi'**
  String get filesCodeOther;

  /// Bu klasöre dosya yükleme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yükle'**
  String get filesUpload;

  /// Aktarım listesi başlığı ve düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Aktarımlar'**
  String get transfersTitle;

  /// Boş aktarım listesi
  ///
  /// In tr, this message translates to:
  /// **'Aktarım yok'**
  String get transfersEmpty;

  /// Tamamlanan aktarımları listeden kaldırma
  ///
  /// In tr, this message translates to:
  /// **'Bitenleri temizle'**
  String get transfersClear;

  /// Aktarım durumu
  ///
  /// In tr, this message translates to:
  /// **'Bekliyor'**
  String get transferQueued;

  /// Aktarım durumu
  ///
  /// In tr, this message translates to:
  /// **'Sürüyor'**
  String get transferRunning;

  /// Aktarım durumu
  ///
  /// In tr, this message translates to:
  /// **'Duraklatıldı'**
  String get transferPaused;

  /// Aktarım durumu
  ///
  /// In tr, this message translates to:
  /// **'Tamamlandı'**
  String get transferDone;

  /// Aktarım durumu
  ///
  /// In tr, this message translates to:
  /// **'Hata'**
  String get transferFailed;

  /// Duraklatılmış aktarımı sürdür
  ///
  /// In tr, this message translates to:
  /// **'Devam et'**
  String get transferResume;

  /// Hatalı aktarımı yeniden dene
  ///
  /// In tr, this message translates to:
  /// **'Yeniden dene'**
  String get transferRetry;

  /// Aktarımı listeden kaldır
  ///
  /// In tr, this message translates to:
  /// **'Kaldır'**
  String get transferRemove;

  /// Çakışmada üzerine yaz
  ///
  /// In tr, this message translates to:
  /// **'Üzerine yaz'**
  String get transferOverwrite;

  /// Çakışmada atla
  ///
  /// In tr, this message translates to:
  /// **'Atla'**
  String get transferSkip;

  /// Yükleme çakışması açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'de bu adla bir dosya var'**
  String get transferConflict;

  /// Değişen dosya bildirimi
  ///
  /// In tr, this message translates to:
  /// **'Dosya PC\'de değiştiği için baştan indirildi'**
  String get transferRestarted;

  /// İndirilen dosyanın yeri
  ///
  /// In tr, this message translates to:
  /// **'Kaydedildi: {path}'**
  String transferSavedTo(String path);

  /// Kuyruğa ekleme bildirimi
  ///
  /// In tr, this message translates to:
  /// **'{name} aktarım listesine eklendi'**
  String transferAdded(String name);

  /// Çoklu kuyruğa ekleme bildirimi
  ///
  /// In tr, this message translates to:
  /// **'{count} dosya aktarım listesine eklendi'**
  String transferAddedMany(int count);

  /// Aktarılan / toplam boyut
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total}'**
  String transferProgress(String done, String total);

  /// Kabuk süreci (explorer.exe, dwm.exe) sonlandırma uyarısı
  ///
  /// In tr, this message translates to:
  /// **'Masaüstü ve görev çubuğu kapanır, geri açmak için PC\'nin başına gitmeniz gerekebilir. Kaydedilmemiş işler kaybolabilir.'**
  String get confirmKillShellBody;

  /// Telefondaki ajanın izin ekranı başlığı
  ///
  /// In tr, this message translates to:
  /// **'İzinler'**
  String get permissionsTitle;

  /// Bu cihaz ekranındaki İzinler girişi
  ///
  /// In tr, this message translates to:
  /// **'{granted}/{total} izin verildi'**
  String permissionsEntrySubtitle(int granted, int total);

  /// İzin verilmiş
  ///
  /// In tr, this message translates to:
  /// **'Verildi'**
  String get permissionGranted;

  /// İzni vermek için Ayarlar'ı açar
  ///
  /// In tr, this message translates to:
  /// **'Ver'**
  String get permissionGrant;

  /// İzin adı
  ///
  /// In tr, this message translates to:
  /// **'Erişilebilirlik hizmeti'**
  String get permAccessibility;

  /// İzin açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Geri, ana ekran, son uygulamalar ve kilitleme için gerekir. Ekranınızı okumaz.'**
  String get permAccessibilityHint;

  /// İzin adı
  ///
  /// In tr, this message translates to:
  /// **'Tüm dosyalara erişim'**
  String get permAllFiles;

  /// İzin açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Telefondaki dosyaları bilgisayardan açmak için gerekir.'**
  String get permAllFilesHint;

  /// İzin adı
  ///
  /// In tr, this message translates to:
  /// **'Rahatsız Etmeyin erişimi'**
  String get permNotificationPolicy;

  /// İzin açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Telefonu bilgisayardan sessize almak için gerekir.'**
  String get permNotificationPolicyHint;

  /// İzin adı
  ///
  /// In tr, this message translates to:
  /// **'Pil kısıtlamasından muaf'**
  String get permBatteryOptimization;

  /// İzin açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Ekran kapanınca bağlantı kopmasın diye gerekir.'**
  String get permBatteryOptimizationHint;

  /// İzin adı
  ///
  /// In tr, this message translates to:
  /// **'Bildirimler'**
  String get permNotifications;

  /// İzin açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan kontrol açıkken bildirimde Durdur düğmesi görünür.'**
  String get permNotificationsHint;

  /// Ajan aç/kapa anahtarı
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonu uzaktan kontrole aç'**
  String get agentSwitchTitle;

  /// Ajan çalışıyor
  ///
  /// In tr, this message translates to:
  /// **'Açık · {connections} bağlı cihaz'**
  String agentRunning(int connections);

  /// Ajan kapalı
  ///
  /// In tr, this message translates to:
  /// **'Kapalı'**
  String get agentStopped;

  /// Yetenek no_permission
  ///
  /// In tr, this message translates to:
  /// **'Telefonda izin verilmedi'**
  String get capNoPermission;

  /// Cihaz modeli
  ///
  /// In tr, this message translates to:
  /// **'Model'**
  String get modelLabel;

  /// Pil sağlığı
  ///
  /// In tr, this message translates to:
  /// **'İyi'**
  String get batteryHealthGood;

  /// Pil sağlığı
  ///
  /// In tr, this message translates to:
  /// **'Aşırı ısınmış'**
  String get batteryHealthOverheat;

  /// Pil sağlığı
  ///
  /// In tr, this message translates to:
  /// **'Arızalı'**
  String get batteryHealthDead;

  /// Pil sağlığı
  ///
  /// In tr, this message translates to:
  /// **'Aşırı gerilim'**
  String get batteryHealthOverVoltage;

  /// Pil sağlığı
  ///
  /// In tr, this message translates to:
  /// **'Soğuk'**
  String get batteryHealthCold;

  /// Pil sağlığı
  ///
  /// In tr, this message translates to:
  /// **'Bilinmiyor'**
  String get batteryHealthUnknown;

  /// Android kontrolleri bölümü başlığı
  ///
  /// In tr, this message translates to:
  /// **'Telefon'**
  String get androidSection;

  /// Global eylemler kapalı
  ///
  /// In tr, this message translates to:
  /// **'Telefonda erişilebilirlik izni verilmedi'**
  String get androidNoAccessibility;

  /// Sessiz kip reddedildi
  ///
  /// In tr, this message translates to:
  /// **'Telefonda Rahatsız Etmeyin erişimi verilmedi'**
  String get androidNoNotificationPolicy;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Geri'**
  String get gaBack;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Ana ekran'**
  String get gaHome;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Son uygulamalar'**
  String get gaRecents;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Bildirimler'**
  String get gaNotifications;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Hızlı ayarlar'**
  String get gaQuickSettings;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Güç menüsü'**
  String get gaPowerDialog;

  /// Global eylem
  ///
  /// In tr, this message translates to:
  /// **'Ekranı kilitle'**
  String get gaLockScreen;

  /// Ses akışı
  ///
  /// In tr, this message translates to:
  /// **'Medya'**
  String get streamMedia;

  /// Ses akışı
  ///
  /// In tr, this message translates to:
  /// **'Zil'**
  String get streamRing;

  /// Ses akışı
  ///
  /// In tr, this message translates to:
  /// **'Bildirim'**
  String get streamNotification;

  /// Ses akışı
  ///
  /// In tr, this message translates to:
  /// **'Alarm'**
  String get streamAlarm;

  /// Ses akışı
  ///
  /// In tr, this message translates to:
  /// **'Arama'**
  String get streamCall;

  /// Zil kipi
  ///
  /// In tr, this message translates to:
  /// **'Normal'**
  String get ringerNormal;

  /// Zil kipi
  ///
  /// In tr, this message translates to:
  /// **'Titreşim'**
  String get ringerVibrate;

  /// Zil kipi
  ///
  /// In tr, this message translates to:
  /// **'Sessiz'**
  String get ringerSilent;

  /// Zil kipi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Zil kipi'**
  String get ringerLabel;

  /// fs.recycle desteklenmeyen ajanda (Android) ilk silme onayı
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda geri dönüşüm kutusu yok. Öğeler kalıcı olarak silinir, geri alamazsınız.'**
  String get filesNoBinBody;

  /// fs.recycle yokken ikinci (kalıcı silme) onayı
  ///
  /// In tr, this message translates to:
  /// **'Öğeler kalıcı olarak silinir, geri alamazsınız.'**
  String get filesPermanentNoBinBody;

  /// Panel: ekran yayını sekmesi
  ///
  /// In tr, this message translates to:
  /// **'Ekran'**
  String get panelScreenTab;

  /// Monitör seçeneği
  ///
  /// In tr, this message translates to:
  /// **'Monitör {n} · {width}×{height}'**
  String screenMonitorLabel(int n, int width, int height);

  /// Birincil monitör etiketi
  ///
  /// In tr, this message translates to:
  /// **'birincil'**
  String get screenPrimary;

  /// Monitör seçici etiketi
  ///
  /// In tr, this message translates to:
  /// **'Monitör'**
  String get screenMonitor;

  /// Kalite seçici etiketi
  ///
  /// In tr, this message translates to:
  /// **'Kalite'**
  String get screenQuality;

  /// Kalite: 2 Mbit/sn
  ///
  /// In tr, this message translates to:
  /// **'Düşük'**
  String get screenQualityLow;

  /// Kalite: 4 Mbit/sn
  ///
  /// In tr, this message translates to:
  /// **'Orta'**
  String get screenQualityMedium;

  /// Kalite: 8 Mbit/sn
  ///
  /// In tr, this message translates to:
  /// **'Yüksek'**
  String get screenQualityHigh;

  /// Ekran sekmesi: yayını başlat düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Yayını başlat'**
  String get screenStart;

  /// Ekran görünümü: yayını durdur
  ///
  /// In tr, this message translates to:
  /// **'Durdur'**
  String get screenStop;

  /// Yayın kurulurken
  ///
  /// In tr, this message translates to:
  /// **'Bağlanılıyor…'**
  String get screenConnecting;

  /// Kare hızı ve tahmini gecikme
  ///
  /// In tr, this message translates to:
  /// **'{fps} fps · {ms} ms'**
  String screenStats(int fps, int ms);

  /// Dokunma kipi: parmak neredeyse imleç orada
  ///
  /// In tr, this message translates to:
  /// **'Doğrudan'**
  String get screenModeDirect;

  /// Dokunma kipi: ekran dokunmatik yüzey
  ///
  /// In tr, this message translates to:
  /// **'Touchpad'**
  String get screenModeTouchpad;

  /// Yazılım klavyesini aç
  ///
  /// In tr, this message translates to:
  /// **'Klavye'**
  String get screenKeyboard;

  /// Ekran sekmesi açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'nin ekranını görün, faresini ve klavyesini buradan kullanın.'**
  String get screenTabHint;

  /// Onaysızken güvenli masaüstü görüntüsü yerine
  ///
  /// In tr, this message translates to:
  /// **'PC\'de kilit ekranı ya da yönetici sorusu açık. Görmek için yönetici onayı gerekir.'**
  String get screenSecureDesktop;

  /// Onay reddedildi/verilmedi bandı
  ///
  /// In tr, this message translates to:
  /// **'Yönetici kontrolü için onay gerekli'**
  String get screenElevationNeeded;

  /// elevated_window nedeni
  ///
  /// In tr, this message translates to:
  /// **'Öndeki pencere yönetici olarak çalışıyor. Kontrol etmek için onay gerekir.'**
  String get screenElevatedWindow;

  /// Yönetici onayı isteme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Onay ver'**
  String get screenElevate;

  /// Anahtar ve ayar başlığı
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu'**
  String get adminMode;

  /// Kapalıyken cihaz sayfasındaki açıklama
  ///
  /// In tr, this message translates to:
  /// **'Korunan işlemler ve yönetici pencereleri için gerekir'**
  String get adminModeHint;

  /// Kapalıyken Bu PC'ye erişim sayfasındaki açıklama
  ///
  /// In tr, this message translates to:
  /// **'Bu ayarları ve eşleşmeleri değiştirmek için gerekir'**
  String get adminModeLocalHint;

  /// Kalan süre
  ///
  /// In tr, this message translates to:
  /// **'Açık. İşlem yapmazsanız {n} dk sonra kapanır'**
  String adminModeMinutesLeft(int n);

  /// Kalan süre, bir dakikadan az
  ///
  /// In tr, this message translates to:
  /// **'Açık. İşlem yapmazsanız {n} sn sonra kapanır'**
  String adminModeSecondsLeft(int n);

  /// Yayın sırasında süre doldu
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu kapandı. Yayın sürüyor'**
  String get adminModeEndedStream;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Denetim günlüğü'**
  String get auditTitle;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yenile ve doğrula'**
  String get auditRefresh;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Daha eskileri göster'**
  String get auditOlder;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Kayıt yok'**
  String get auditEmpty;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Kayıtlar 180 gün saklanır'**
  String get auditEnd;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Cihaz'**
  String get auditDevice;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bütün cihazlar'**
  String get auditAllDevices;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Sonuç'**
  String get auditResult;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bütün sonuçlar'**
  String get auditAllResults;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bütün tarihler'**
  String get auditAllDates;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Tarih süzgecini kaldır'**
  String get auditClearDates;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'İzin verildi'**
  String get auditAllowed;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Reddedildi'**
  String get auditDenied;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Başarısız'**
  String get auditFailed;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Günlük değiştirilmemiş'**
  String get auditIntact;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'{n} kayıt doğrulandı'**
  String auditIntactHint(int n);

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Günlük değiştirilmiş olabilir'**
  String get auditTampered;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Günlüğü bilerek sıfırladım'**
  String get auditAccept;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'{id} numaralı kaydın içeriği değiştirilmiş.'**
  String auditProblemChanged(int id);

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'{id} numaralı kayıt silinmiş.'**
  String auditProblemMissingOne(int id);

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'{from} ile {to} arasındaki kayıtlar silinmiş.'**
  String auditProblemMissing(int from, int to);

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazın daha önce gördüğü son kayıt günlükte yok ya da farklı.'**
  String get auditProblemRewritten;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bilinmeyen bir tutarsızlık var.'**
  String get auditProblemUnknown;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu açma'**
  String get auditElevationBegin;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu kapandı'**
  String get auditElevationEnd;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ayarını değiştirme'**
  String get auditSettings;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yeni cihaz eşleştirme'**
  String get auditPairing;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmeyi kaldırma'**
  String get auditRevoke;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Otomasyon kaydetme'**
  String get auditAutomationSave;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Otomasyon silme'**
  String get auditAutomationRemove;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Denetim günlüğünü okuma'**
  String get auditRead;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Denetim günlüğünü doğrulama'**
  String get auditVerified;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı kapatma'**
  String get auditShutdown;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yeniden başlatma'**
  String get auditRestart;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Kapatmayı iptal etme'**
  String get auditPowerCancel;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Uyku'**
  String get auditSleep;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Hazırda bekletme'**
  String get auditHibernate;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Oturumu kapatma'**
  String get auditLogoff;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Ekranı kilitleme'**
  String get auditLock;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'İşlem sonlandırma'**
  String get auditKill;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Uygulama başlatma'**
  String get auditLaunch;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Pencere kapatma'**
  String get auditWindowClose;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Panoyu okuma'**
  String get auditClipRead;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Panoya yazma'**
  String get auditClipWrite;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Klasör oluşturma'**
  String get auditMkdir;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yeniden adlandırma'**
  String get auditRename;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Dosya silme'**
  String get auditDelete;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Ekran yayını başlatma'**
  String get auditScreen;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Oyun kolu açma'**
  String get auditPad;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu kapalıydı'**
  String get auditWhyAdmin;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Yanlış parola'**
  String get auditWhyPassword;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla yanlış deneme'**
  String get auditWhyLocked;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Süre doldu'**
  String get auditWhyIdle;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Kullanıcı kapattı'**
  String get auditWhyEnded;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu'**
  String get auditWhyDisconnected;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Eşleşme kaldırıldı'**
  String get auditWhyRevoked;

  /// Denetim günlüğü
  ///
  /// In tr, this message translates to:
  /// **'Windows kullanıcısı değişti'**
  String get auditWhyUserChanged;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Sıkı mod'**
  String get strictMode;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan yapılan her işlem için Yönetici Modu gerekir.'**
  String get strictModeHint;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayarda sıkı mod açık. Devam etmek için Yönetici Modu\'nu açın.'**
  String get strictModeRemote;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Yalnız bilgisayardan değiştirilir'**
  String get strictModeOnPc;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Açık'**
  String get settingOn;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Kapalı'**
  String get settingOff;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu\'nu aç'**
  String get adminModeOpen;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu kapandığı için bitti'**
  String get screenStopAdmin;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın ayarları'**
  String get remotePcSettings;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Değiştirmek için Yönetici Modu gerekir.'**
  String get remotePcSettingsHint;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz'**
  String get thisDeviceMark;

  /// Uzaktan ayarlar ve sıkı mod
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz bilgisayarı artık yönetemez ve bilgisayar listeden çıkar.'**
  String get revokeSelfBody;

  /// Ayar
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu süresi'**
  String get elevationIdle;

  /// Ayar açıklaması
  ///
  /// In tr, this message translates to:
  /// **'İşlem yapmazsanız bu süre sonunda kapanır'**
  String get elevationIdleHint;

  /// Süre seçeneği
  ///
  /// In tr, this message translates to:
  /// **'{n} dk'**
  String elevationIdleMinutes(int n);

  /// admin_required hatası
  ///
  /// In tr, this message translates to:
  /// **'Bu işlem için Yönetici Modu\'nu açın.'**
  String get errAdminRequired;

  /// Onay penceresi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu'**
  String get elevationTitle;

  /// Parola yöntemi açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'de oturumu açık olan kişinin Windows parolasını girin. Parola saklanmaz.'**
  String get elevationPasswordBody;

  /// Parola alanı
  ///
  /// In tr, this message translates to:
  /// **'Windows parolası'**
  String get elevationPasswordLabel;

  /// Parolayı gönder
  ///
  /// In tr, this message translates to:
  /// **'Onayla'**
  String get elevationConfirm;

  /// Yanlış parola
  ///
  /// In tr, this message translates to:
  /// **'Parola yanlış. Kalan deneme: {remaining}'**
  String elevationBadPassword(int remaining);

  /// Parola kilidi
  ///
  /// In tr, this message translates to:
  /// **'Çok fazla yanlış deneme oldu. {minutes} dk {seconds} sn sonra yeniden deneyin.'**
  String elevationLockedOut(int minutes, int seconds);

  /// PC'de onay yöntemi açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'nin başındaki kişi soruya \"Evet\" demeli.'**
  String get elevationPromptBody;

  /// Geri sayım
  ///
  /// In tr, this message translates to:
  /// **'PC\'de onay bekleniyor… {seconds} sn'**
  String elevationWaiting(int seconds);

  /// Onay reddedildi
  ///
  /// In tr, this message translates to:
  /// **'PC\'de reddedildi'**
  String get elevationRejected;

  /// 60 sn'de yanıt yok
  ///
  /// In tr, this message translates to:
  /// **'PC\'de yanıt verilmedi'**
  String get elevationTimeout;

  /// prompt yönteminde kullanıcı oturumu yok
  ///
  /// In tr, this message translates to:
  /// **'PC\'de oturum açık değil'**
  String get elevationNoSession;

  /// screen.start busy
  ///
  /// In tr, this message translates to:
  /// **'Başka bir ekran yayını sürüyor'**
  String get screenErrBusy;

  /// screen.start unsupported
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayarda ekran yayını kullanılamıyor'**
  String get screenErrUnsupported;

  /// screen.start internal
  ///
  /// In tr, this message translates to:
  /// **'PC\'de görüntü kodlayıcısı açılamadı'**
  String get screenErrEncoder;

  /// Durma nedeni: client
  ///
  /// In tr, this message translates to:
  /// **'Yayın durduruldu'**
  String get screenStopClient;

  /// Durma nedeni: connection
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu'**
  String get screenStopConnection;

  /// Durma nedeni: ice
  ///
  /// In tr, this message translates to:
  /// **'Görüntü bağlantısı koptu'**
  String get screenStopIce;

  /// Durma nedeni: session_change
  ///
  /// In tr, this message translates to:
  /// **'PC\'de oturum değişti'**
  String get screenStopSession;

  /// Durma nedeni: helper_exit
  ///
  /// In tr, this message translates to:
  /// **'PC\'deki ekran yardımcısı kapandı'**
  String get screenStopHelper;

  /// Uygulama arka plana geçti
  ///
  /// In tr, this message translates to:
  /// **'Uygulama arka plana geçtiği için yayın durdu'**
  String get screenStopPaused;

  /// Durma nedeni: error ya da bilinmeyen
  ///
  /// In tr, this message translates to:
  /// **'Yayın bir hata nedeniyle durdu'**
  String get screenStopError;

  /// Bu cihaz: yönetici penceresi/güvenli masaüstü kontrolü için onay yöntemi başlığı
  ///
  /// In tr, this message translates to:
  /// **'Yönetici kontrolü onayı'**
  String get elevationMethodSection;

  /// Onay yöntemi açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Yönetici pencerelerini uzaktan kontrol etmeden önce sorulur.'**
  String get elevationMethodHint;

  /// Onay yöntemi: kumandada Windows parolası girilir
  ///
  /// In tr, this message translates to:
  /// **'Windows parolası'**
  String get elevationMethodPassword;

  /// Parola yöntemi açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Bağlanan kişi bu PC\'nin Windows parolasını girer'**
  String get elevationMethodPasswordHint;

  /// Onay yöntemi: PC'nin başındaki kişi Evet der
  ///
  /// In tr, this message translates to:
  /// **'PC\'de onay'**
  String get elevationMethodPrompt;

  /// PC'de onay yöntemi açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'nin başındaki kişi 60 saniye içinde onaylar'**
  String get elevationMethodPromptHint;

  /// Ayar kaydı hatası
  ///
  /// In tr, this message translates to:
  /// **'Ayar kaydedilemedi: {error}'**
  String settingSaveFailed(String error);

  /// No description provided for @screenCaptureFailed.
  ///
  /// In tr, this message translates to:
  /// **'Klavye yakalanamadı. Sistem kısayolları bu PC\'de çalışır.'**
  String get screenCaptureFailed;

  /// No description provided for @screenCaptureStart.
  ///
  /// In tr, this message translates to:
  /// **'Klavyeyi yakala'**
  String get screenCaptureStart;

  /// No description provided for @screenCaptureStop.
  ///
  /// In tr, this message translates to:
  /// **'Klavyeyi bırak'**
  String get screenCaptureStop;

  /// No description provided for @screenCaptureHint.
  ///
  /// In tr, this message translates to:
  /// **'Bırakmak için sağ Ctrl'**
  String get screenCaptureHint;

  /// No description provided for @screenLockPc.
  ///
  /// In tr, this message translates to:
  /// **'Karşı PC\'yi kilitle'**
  String get screenLockPc;

  /// No description provided for @screenSendSas.
  ///
  /// In tr, this message translates to:
  /// **'Ctrl+Alt+Del gönder'**
  String get screenSendSas;

  /// No description provided for @errSasNotAllowed.
  ///
  /// In tr, this message translates to:
  /// **'Karşı PC\'de izin kapalı. O PC\'de Ayarlar → Bu PC\'ye erişim bölümünden açın.'**
  String get errSasNotAllowed;

  /// No description provided for @errSasUnsupported.
  ///
  /// In tr, this message translates to:
  /// **'Karşı PC\'deki sürüm bunu desteklemiyor. O PC\'yi güncelleyin.'**
  String get errSasUnsupported;

  /// No description provided for @allowSas.
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan Ctrl+Alt+Del'**
  String get allowSas;

  /// No description provided for @allowSasHint.
  ///
  /// In tr, this message translates to:
  /// **'Başka bir PC\'den gönderilebilir. Bir Windows ayarı değişir, kapatınca geri alınır.'**
  String get allowSasHint;

  /// No description provided for @screenSelf.
  ///
  /// In tr, this message translates to:
  /// **'Bu PC\'nin kendi ekranı kontrol edilemez.'**
  String get screenSelf;

  /// Ekran görünümü: tam ekrana geç (sistem çubukları gizlenir)
  ///
  /// In tr, this message translates to:
  /// **'Tam ekran'**
  String get screenFullscreen;

  /// Ekran görünümü: tam ekrandan çık
  ///
  /// In tr, this message translates to:
  /// **'Tam ekrandan çık'**
  String get screenExitFullscreen;

  /// Ekran görünümü: yakınlaştırma düğmelerini açan düğme
  ///
  /// In tr, this message translates to:
  /// **'Yakınlaştırma'**
  String get screenZoom;

  /// Ekran görünümü: yakınlaştırma düğmelerini gizler
  ///
  /// In tr, this message translates to:
  /// **'Yakınlaştırma düğmelerini gizle'**
  String get screenZoomHide;

  /// Ekran görünümü: görüntüyü büyütür
  ///
  /// In tr, this message translates to:
  /// **'Yakınlaştır'**
  String get screenZoomIn;

  /// Ekran görünümü: görüntüyü küçültür
  ///
  /// In tr, this message translates to:
  /// **'Uzaklaştır'**
  String get screenZoomOut;

  /// Ekran görünümü: görüntünün tamamını gösterir
  ///
  /// In tr, this message translates to:
  /// **'Sığdır'**
  String get screenZoomFit;

  /// Ekran görünümü: görüntü boşlukları doldurur
  ///
  /// In tr, this message translates to:
  /// **'Doldur'**
  String get screenZoomFill;

  /// Ekran görünümü: büyütülmüş görüntü imleçle kayar
  ///
  /// In tr, this message translates to:
  /// **'Fareyi takip'**
  String get screenZoomFollow;

  /// Ekran görünümü: büyütülmüş alan yerinde durur
  ///
  /// In tr, this message translates to:
  /// **'Sabit alan'**
  String get screenZoomFixed;

  /// Ekran görünümü: büyütülecek yer parmakla çerçevelenir
  ///
  /// In tr, this message translates to:
  /// **'Alan seç'**
  String get screenZoomSelect;

  /// Alan seçerken görüntünün üstünde
  ///
  /// In tr, this message translates to:
  /// **'Büyütmek istediğiniz yeri çerçeveleyin'**
  String get screenZoomSelectHint;

  /// Küçük harita sürüklenince kısa bildirim
  ///
  /// In tr, this message translates to:
  /// **'Sabit alana geçildi'**
  String get screenZoomFixedNow;

  /// İzlenen fare başka bir ekrana geçince
  ///
  /// In tr, this message translates to:
  /// **'Fare {screen}. ekranda'**
  String screenCursorAway(int screen);

  /// Farenin bulunduğu ekranı gösterir
  ///
  /// In tr, this message translates to:
  /// **'O ekrana geç'**
  String get screenCursorGo;

  /// Küçük haritanın ekran okuyucudaki adı
  ///
  /// In tr, this message translates to:
  /// **'Görünen alan'**
  String get screenZoomMap;

  /// Ekran görünümü: alttaki Ctrl, Esc, F1 çubuğunu gizler
  ///
  /// In tr, this message translates to:
  /// **'Kısayol tuşlarını gizle'**
  String get screenKeysHide;

  /// Ekran görünümü: alttaki Ctrl, Esc, F1 çubuğunu gösterir
  ///
  /// In tr, this message translates to:
  /// **'Kısayol tuşlarını göster'**
  String get screenKeysShow;

  /// Tam ekranda üst çubuğu açan küçük düğme
  ///
  /// In tr, this message translates to:
  /// **'Menü'**
  String get screenMenu;

  /// Ekran sekmesi: göstergesiz yönetici bağlantısı seçeneği (ADR-0029)
  ///
  /// In tr, this message translates to:
  /// **'Yönetici olarak bağlan'**
  String get screenAdminConnect;

  /// Yönetici olarak bağlan açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC\'deki \"ekran izleniyor\" yazısı kapanır. Bağlanırken onay istenir.'**
  String get screenAdminConnectHint;

  /// screen.start indicator_not_allowed
  ///
  /// In tr, this message translates to:
  /// **'PC bu yazıyı gizlemeye izin vermiyor. PC\'de Ayarlar → Bu PC\'ye erişim bölümünden izin verin.'**
  String get screenErrIndicatorNotAllowed;

  /// Yönetici bağlantısı onaylandı, gösterge kapandı
  ///
  /// In tr, this message translates to:
  /// **'PC\'deki gösterge kapatıldı'**
  String get screenIndicatorHidden;

  /// Bu cihaz: ADR-0029 izin anahtarı
  ///
  /// In tr, this message translates to:
  /// **'Yönetici bağlantısında göstergeyi gizleme'**
  String get allowHiddenIndicator;

  /// İzin anahtarı açıklaması
  ///
  /// In tr, this message translates to:
  /// **'\"Ekran izleniyor\" yazısı gizlenebilir. Her bağlantı günlüğe yazılır.'**
  String get allowHiddenIndicatorHint;

  /// Bu cihaz (telefon): ekran paylaşımı kartı başlığı
  ///
  /// In tr, this message translates to:
  /// **'Ekran paylaşımı'**
  String get screenShareSection;

  /// ADR-0030 §1 açık tut anahtarı
  ///
  /// In tr, this message translates to:
  /// **'Ekran paylaşımını açık tut'**
  String get keepSharing;

  /// Açık tut açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Bir kez onaylarsınız, sonraki bağlantılarda sorulmaz. Ekran kaydı simgesi açık kalır.'**
  String get keepSharingHint;

  /// ADR-0031 anahtarı
  ///
  /// In tr, this message translates to:
  /// **'Ekran kaydı onayını otomatik ver'**
  String get autoConsent;

  /// Otomatik onay açıklaması
  ///
  /// In tr, this message translates to:
  /// **'PC ekranı isteyince onay kendiliğinden verilir. Erişilebilirlik izni gerekir.'**
  String get autoConsentHint;

  /// Otomatik onay devre dışıyken not
  ///
  /// In tr, this message translates to:
  /// **'Erişilebilirlik izni kapalı'**
  String get autoConsentNeedsAccessibility;

  /// Ekran paylaşımı ayarı kaydedilemedi
  ///
  /// In tr, this message translates to:
  /// **'Ayar kaydedilemedi: {error}'**
  String screenSettingSaveFailed(String error);

  /// Android: screen.consentPending
  ///
  /// In tr, this message translates to:
  /// **'Telefonda onay bekleniyor'**
  String get screenConsentPending;

  /// Android: otomatik onay açık
  ///
  /// In tr, this message translates to:
  /// **'Otomatik onay deneniyor…'**
  String get screenConsentAuto;

  /// screen.start consent_denied
  ///
  /// In tr, this message translates to:
  /// **'Telefonda ekran kaydı onayı reddedildi.'**
  String get screenErrConsentDenied;

  /// screen.start consent_timeout
  ///
  /// In tr, this message translates to:
  /// **'Telefonda 60 saniye içinde onay verilmedi.'**
  String get screenErrConsentTimeout;

  /// screen.stopped projection_revoked
  ///
  /// In tr, this message translates to:
  /// **'Ekran paylaşımı telefonda durduruldu.'**
  String get screenStopProjectionRevoked;

  /// Android yan çubuğu
  ///
  /// In tr, this message translates to:
  /// **'Geri'**
  String get androidBack;

  /// Android yan çubuğu
  ///
  /// In tr, this message translates to:
  /// **'Ana ekran'**
  String get androidHome;

  /// Android yan çubuğu
  ///
  /// In tr, this message translates to:
  /// **'Son uygulamalar'**
  String get androidRecents;

  /// Android yan çubuğu
  ///
  /// In tr, this message translates to:
  /// **'Bildirimler'**
  String get androidNotifications;

  /// Android yan çubuğu
  ///
  /// In tr, this message translates to:
  /// **'Kilitle'**
  String get androidLock;

  /// Cihaz bölümü (kutu ve menü)
  ///
  /// In tr, this message translates to:
  /// **'Genel bakış'**
  String get sectionOverview;

  /// Cihaz bölümü (kutu ve menü)
  ///
  /// In tr, this message translates to:
  /// **'Telefon tuşları'**
  String get sectionKeys;

  /// Cihaz bölümü (kutu ve menü)
  ///
  /// In tr, this message translates to:
  /// **'Ses ve medya'**
  String get sectionAudio;

  /// Cihazın ağ durumu
  ///
  /// In tr, this message translates to:
  /// **'Bağlı'**
  String get presenceConnected;

  /// Cihazın ağ durumu
  ///
  /// In tr, this message translates to:
  /// **'Ağda görünüyor'**
  String get presenceOnNetwork;

  /// Cihazın ağ durumu
  ///
  /// In tr, this message translates to:
  /// **'Ağda görünmüyor'**
  String get presenceNotSeen;

  /// Cihazın ağ durumu
  ///
  /// In tr, this message translates to:
  /// **'Durum bilinmiyor'**
  String get presenceUnknown;

  /// Cihaz durumu, telefonda
  ///
  /// In tr, this message translates to:
  /// **'Wi-Fi ile bağlı'**
  String get presenceWifiConnected;

  /// Cihaz durumu, telefonda
  ///
  /// In tr, this message translates to:
  /// **'Wi-Fi'**
  String get presenceWifi;

  /// Cihaz durumu
  ///
  /// In tr, this message translates to:
  /// **'Aranıyor…'**
  String get presenceSearching;

  /// Cihaz durumu
  ///
  /// In tr, this message translates to:
  /// **'Ulaşılamıyor'**
  String get presenceUnreachable;

  /// Cihaz durumu
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth'**
  String get presenceBluetooth;

  /// Cihaz durumu
  ///
  /// In tr, this message translates to:
  /// **'Wi-Fi\'de yok, Bluetooth\'la eşli'**
  String get presenceBluetoothPaired;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar'**
  String get settingsTitle;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Görünüm'**
  String get settingsLook;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Uygulama'**
  String get settingsApp;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Ad, açılış, dosyalar'**
  String get settingsAppHint;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı'**
  String get settingsConnection;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Yeniden bağlanma, ağ, adres'**
  String get settingsConnectionHint;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Ekran ve kontrol'**
  String get settingsScreen;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Kalite ve kontrol'**
  String get settingsScreenHint;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'{count} eşleşmiş cihaz'**
  String settingsDevicesHint(int count);

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Bu PC\'ye erişim'**
  String get settingsAccessPc;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Bu telefona erişim'**
  String get settingsAccessPhone;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Kumandalar ve yönetici onayı'**
  String get settingsAccessPcHint;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Kumandalar, izinler, ekran paylaşımı'**
  String get settingsAccessPhoneHint;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Hakkında'**
  String get settingsAbout;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Sürüm {version}'**
  String settingsAboutHint(String version);

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Geri'**
  String get goBack;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Mod'**
  String get lookMode;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Sistem'**
  String get lookSystem;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Aydınlık'**
  String get lookLight;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Karanlık'**
  String get lookDark;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Tema'**
  String get lookTheme;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Klasik'**
  String get themeClassic;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Grafit'**
  String get themeGraphite;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Gece'**
  String get themeNight;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Orman'**
  String get themeForest;

  /// Ayarlar
  ///
  /// In tr, this message translates to:
  /// **'Kehribar'**
  String get themeAmber;

  /// Telefon menüsü ve yan menü
  ///
  /// In tr, this message translates to:
  /// **'Menü'**
  String get menuTitle;

  /// Telefon menüsü ve yan menü
  ///
  /// In tr, this message translates to:
  /// **'Menüyü kapat'**
  String get menuClose;

  /// Telefon menüsü, cihaz seçili değilken
  ///
  /// In tr, this message translates to:
  /// **'Cihaz seçince işlevleri burada görünür.'**
  String get menuPickDevice;

  /// No description provided for @lockTitle.
  ///
  /// In tr, this message translates to:
  /// **'Ayar kilidi'**
  String get lockTitle;

  /// No description provided for @lockOff.
  ///
  /// In tr, this message translates to:
  /// **'Kapalı'**
  String get lockOff;

  /// No description provided for @lockWaiting.
  ///
  /// In tr, this message translates to:
  /// **'Onay bekleniyor'**
  String get lockWaiting;

  /// No description provided for @lockOnFor.
  ///
  /// In tr, this message translates to:
  /// **'Kilitli: {names}'**
  String lockOnFor(String names);

  /// No description provided for @lockBody.
  ///
  /// In tr, this message translates to:
  /// **'Seçilen hesap ekrandayken uzaktan kontrol ayarları ve eşleşmeler yalnız ebeveyn parolasıyla değişir.'**
  String get lockBody;

  /// No description provided for @lockAccounts.
  ///
  /// In tr, this message translates to:
  /// **'Hangi hesaplarda?'**
  String get lockAccounts;

  /// No description provided for @lockAsk.
  ///
  /// In tr, this message translates to:
  /// **'Onay iste'**
  String get lockAsk;

  /// No description provided for @lockWaitingBody.
  ///
  /// In tr, this message translates to:
  /// **'{device} üzerinde Uzaktan Kontrol\'ü açın ve ebeveyn parolasıyla onaylayın. Sonraki değişiklikler sorulmaz.'**
  String lockWaitingBody(String device);

  /// No description provided for @lockDenied.
  ///
  /// In tr, this message translates to:
  /// **'Onay verilmedi, hiçbir şey değişmedi'**
  String get lockDenied;

  /// No description provided for @lockOther.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi başka bir cihaz yönetiyor'**
  String get lockOther;

  /// No description provided for @lockManagedBy.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi {device} yönetiyor'**
  String lockManagedBy(String device);

  /// No description provided for @lockManagedByBody.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi o cihazdan ya da bilgisayarda ebeveyn parolasıyla kaldırabilirsiniz.'**
  String get lockManagedByBody;

  /// No description provided for @lockManagerGone.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi kuran {device} artık eşleşmiş değil. Onay isterseniz kilidi bu cihaz yönetir.'**
  String lockManagerGone(String device);

  /// No description provided for @lockNoAccount.
  ///
  /// In tr, this message translates to:
  /// **'Kilitlenecek hesap yok'**
  String get lockNoAccount;

  /// No description provided for @lockNoAccountBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayardaki hesapların hepsi yönetici. Standart bir hesap açın ya da kendi hesabınızı Dijital denge\'den Birine ver ile verin.'**
  String get lockNoAccountBody;

  /// No description provided for @lockUnavailable.
  ///
  /// In tr, this message translates to:
  /// **'Cihaza ulaşılamıyor'**
  String get lockUnavailable;

  /// No description provided for @lockOwnHint.
  ///
  /// In tr, this message translates to:
  /// **'Birine verdiğinizde kilitlenir, geri alınca açılır'**
  String get lockOwnHint;

  /// No description provided for @lockOwnSetup.
  ///
  /// In tr, this message translates to:
  /// **'Kendi hesabınız, Dijital denge\'de ilk kez Birine ver\'e dokunduktan sonra burada görünür.'**
  String get lockOwnSetup;

  /// No description provided for @lockAdminTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu hesap yönetici'**
  String get lockAdminTitle;

  /// No description provided for @lockAdminBody.
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı verdiğiniz kişi bu hesapta uzaktan kontrolü kaldırabilir. Kilidin sağlam olması için ona standart bir hesap açın.'**
  String get lockAdminBody;

  /// No description provided for @lockAdminSteps.
  ///
  /// In tr, this message translates to:
  /// **'1. Windows Ayarlar → Hesaplar → Diğer kullanıcılar → Hesap ekle\'yi açın.\n2. Hesap türü Standart kullanıcı kalsın.\n3. Bilgisayarı verirken o hesaba geçin.\n4. Bu sayfada o hesabı seçin.'**
  String get lockAdminSteps;

  /// No description provided for @lockAskOwn.
  ///
  /// In tr, this message translates to:
  /// **'{account} yalnız başkasına verildiğinde kilitlenir.'**
  String lockAskOwn(String account);

  /// No description provided for @lockAsking.
  ///
  /// In tr, this message translates to:
  /// **'{device} izin istiyor'**
  String lockAsking(String device);

  /// No description provided for @lockAskingRow.
  ///
  /// In tr, this message translates to:
  /// **'İzin istiyor'**
  String get lockAskingRow;

  /// No description provided for @lockPermit.
  ///
  /// In tr, this message translates to:
  /// **'10 dk izin ver'**
  String get lockPermit;

  /// No description provided for @lockPermitHint.
  ///
  /// In tr, this message translates to:
  /// **'Kilitli yerler açılır, süre bitince yeniden kilitlenir'**
  String get lockPermitHint;

  /// No description provided for @lockPermitLeft.
  ///
  /// In tr, this message translates to:
  /// **'İzin sürüyor, {left}'**
  String lockPermitLeft(String left);

  /// No description provided for @lockPermitEnd.
  ///
  /// In tr, this message translates to:
  /// **'Bitir'**
  String get lockPermitEnd;

  /// No description provided for @lockCode.
  ///
  /// In tr, this message translates to:
  /// **'Kurtarma kodu'**
  String get lockCode;

  /// No description provided for @lockCodeMissing.
  ///
  /// In tr, this message translates to:
  /// **'Yöneten cihaz kaybolursa kilidi bu kod açar. Henüz almadınız.'**
  String get lockCodeMissing;

  /// No description provided for @lockCodeSaved.
  ///
  /// In tr, this message translates to:
  /// **'Yöneten cihaz kaybolursa kilidi bu kod açar'**
  String get lockCodeSaved;

  /// No description provided for @lockCodeGet.
  ///
  /// In tr, this message translates to:
  /// **'Kodu al'**
  String get lockCodeGet;

  /// No description provided for @lockCodeRenew.
  ///
  /// In tr, this message translates to:
  /// **'Yenile'**
  String get lockCodeRenew;

  /// No description provided for @lockCodeRenewAsk.
  ///
  /// In tr, this message translates to:
  /// **'Yeni kod alınsın mı?'**
  String get lockCodeRenewAsk;

  /// No description provided for @lockCodeRenewBody.
  ///
  /// In tr, this message translates to:
  /// **'Eski kod artık çalışmaz.'**
  String get lockCodeRenewBody;

  /// No description provided for @lockCodeWrite.
  ///
  /// In tr, this message translates to:
  /// **'Kurtarma kodunu yazın'**
  String get lockCodeWrite;

  /// No description provided for @lockCodeWriteBody.
  ///
  /// In tr, this message translates to:
  /// **'Yöneten cihaz kaybolursa kilidi bu kod açar. Bir daha gösterilmez.'**
  String get lockCodeWriteBody;

  /// No description provided for @lockCodeDone.
  ///
  /// In tr, this message translates to:
  /// **'Yazdım, bitir'**
  String get lockCodeDone;

  /// No description provided for @lockManagers.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi yönetenler'**
  String get lockManagers;

  /// No description provided for @lockManagerSelf.
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz'**
  String get lockManagerSelf;

  /// No description provided for @lockManagerAdd.
  ///
  /// In tr, this message translates to:
  /// **'Yedek yönetici ekle'**
  String get lockManagerAdd;

  /// No description provided for @lockManagerAddHint.
  ///
  /// In tr, this message translates to:
  /// **'Seçtiğiniz cihaz da izin verebilir ve kilidi kaldırabilir'**
  String get lockManagerAddHint;

  /// No description provided for @lockManagerNone.
  ///
  /// In tr, this message translates to:
  /// **'Eklenecek başka eşleşmiş cihaz yok'**
  String get lockManagerNone;

  /// No description provided for @lockManagerRemove.
  ///
  /// In tr, this message translates to:
  /// **'{device} artık yönetmesin mi?'**
  String lockManagerRemove(String device);

  /// No description provided for @lockLockedTitle.
  ///
  /// In tr, this message translates to:
  /// **'Bu bölümü {device} kilitledi'**
  String lockLockedTitle(String device);

  /// No description provided for @lockRequest.
  ///
  /// In tr, this message translates to:
  /// **'İzin iste'**
  String get lockRequest;

  /// No description provided for @lockRequested.
  ///
  /// In tr, this message translates to:
  /// **'İzin istendi, yanıt bekleniyor'**
  String get lockRequested;

  /// No description provided for @lockRefused.
  ///
  /// In tr, this message translates to:
  /// **'İzin verilmedi'**
  String get lockRefused;

  /// No description provided for @lockTooSoon.
  ///
  /// In tr, this message translates to:
  /// **'İzin az önce reddedildi, biraz sonra yeniden isteyin'**
  String get lockTooSoon;

  /// No description provided for @lockByPassword.
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolasıyla aç'**
  String get lockByPassword;

  /// No description provided for @lockByCode.
  ///
  /// In tr, this message translates to:
  /// **'Kurtarma koduyla kilidi kaldır'**
  String get lockByCode;

  /// No description provided for @lockCodeLabel.
  ///
  /// In tr, this message translates to:
  /// **'12 haneli kod'**
  String get lockCodeLabel;

  /// No description provided for @lockRemoved.
  ///
  /// In tr, this message translates to:
  /// **'Kilit kalktı'**
  String get lockRemoved;

  /// No description provided for @pcAlertLock.
  ///
  /// In tr, this message translates to:
  /// **'Ayar kilidinde izin istenince'**
  String get pcAlertLock;

  /// No description provided for @pcAlertLockSubtitle.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi bu telefon yönetiyorsa haber verilir'**
  String get pcAlertLockSubtitle;

  /// No description provided for @auditLockPermit.
  ///
  /// In tr, this message translates to:
  /// **'Ayar kilidinde izin'**
  String get auditLockPermit;

  /// No description provided for @lockOnPhone.
  ///
  /// In tr, this message translates to:
  /// **'Kilitli'**
  String get lockOnPhone;

  /// No description provided for @lockBodyPhone.
  ///
  /// In tr, this message translates to:
  /// **'Bu telefondaki uzaktan kontrol ayarları ve eşleşmeler yalnız izninizle değişir.'**
  String get lockBodyPhone;

  /// No description provided for @lockWaitingPhone.
  ///
  /// In tr, this message translates to:
  /// **'{device} üzerinde Uzaktan Kontrol\'ü açıp onaylayın. Sonraki değişiklikler sorulmaz.'**
  String lockWaitingPhone(String device);

  /// No description provided for @lockManagedByPhone.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi o cihazdan ya da telefonda kurtarma koduyla kaldırabilirsiniz.'**
  String get lockManagedByPhone;

  /// No description provided for @lockPhoneLimits.
  ///
  /// In tr, this message translates to:
  /// **'Kilit neyi engelleyemez?'**
  String get lockPhoneLimits;

  /// No description provided for @lockPhoneLimitsBody.
  ///
  /// In tr, this message translates to:
  /// **'Telefonu kullanan kişi uygulamayı kaldırabilir, verilerini silebilir ya da telefonu güvenli modda açabilir. Android bunları kapatmaya izin vermiyor.'**
  String get lockPhoneLimitsBody;

  /// No description provided for @lockPhoneLost.
  ///
  /// In tr, this message translates to:
  /// **'Telefona 24 saat ulaşılamazsa size haber veririz.'**
  String get lockPhoneLost;

  /// No description provided for @lockLocalPhone.
  ///
  /// In tr, this message translates to:
  /// **'{device} kilitledi, değiştirmek için izin gerekiyor'**
  String lockLocalPhone(String device);

  /// No description provided for @lockOpen.
  ///
  /// In tr, this message translates to:
  /// **'Aç'**
  String get lockOpen;

  /// No description provided for @lockAskTitlePhone.
  ///
  /// In tr, this message translates to:
  /// **'{device} bu telefonun ayarlarını kilitlemek istiyor'**
  String lockAskTitlePhone(String device);

  /// No description provided for @lockAskBodyPhone.
  ///
  /// In tr, this message translates to:
  /// **'Onaylarsanız uzaktan kontrol ayarları ve eşleşmeler yalnız o cihazın izniyle değişir.'**
  String get lockAskBodyPhone;

  /// No description provided for @pcAlertLockPhone.
  ///
  /// In tr, this message translates to:
  /// **'Telefona 24 saat ulaşılamazsa da haber verilir'**
  String get pcAlertLockPhone;

  /// No description provided for @capLocked.
  ///
  /// In tr, this message translates to:
  /// **'Kilitli'**
  String get capLocked;

  /// No description provided for @lockFunctions.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlarla birlikte kilitlensin'**
  String get lockFunctions;

  /// No description provided for @lockFunctionsHint.
  ///
  /// In tr, this message translates to:
  /// **'Seçtikleriniz kilitli cihazdaki Uzaktan Kontrol\'de açılmaz. Siz yönetmeye devam edersiniz.'**
  String get lockFunctionsHint;

  /// No description provided for @lockAskFunctions.
  ///
  /// In tr, this message translates to:
  /// **'Şunlar da kilitlenir: {names}'**
  String lockAskFunctions(String names);

  /// No description provided for @voiceFunctionLocked.
  ///
  /// In tr, this message translates to:
  /// **'Bu işlev kilitli.'**
  String get voiceFunctionLocked;

  /// No description provided for @lockWholeApp.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamanın tamamı'**
  String get lockWholeApp;

  /// No description provided for @lockWholeAppHint.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama açılınca yalnız kilit ekranı görünür'**
  String get lockWholeAppHint;

  /// No description provided for @lockWholeAppNote.
  ///
  /// In tr, this message translates to:
  /// **'Siz yönetmeye devam edersiniz.'**
  String get lockWholeAppNote;

  /// No description provided for @lockAskApp.
  ///
  /// In tr, this message translates to:
  /// **'Uygulamanın tamamı da kilitlenir, yalnız kilit ekranı görünür.'**
  String get lockAskApp;

  /// No description provided for @lockScreenTitle.
  ///
  /// In tr, this message translates to:
  /// **'Uygulama kilitli'**
  String get lockScreenTitle;

  /// No description provided for @lockScreenPc.
  ///
  /// In tr, this message translates to:
  /// **'{device} yönetiyor. Bilgisayarı kullanmaya devam edebilirsin.'**
  String lockScreenPc(String device);

  /// No description provided for @lockScreenPhone.
  ///
  /// In tr, this message translates to:
  /// **'{device} yönetiyor. Telefonu kullanmaya devam edebilirsin.'**
  String lockScreenPhone(String device);

  /// No description provided for @lockRemove.
  ///
  /// In tr, this message translates to:
  /// **'Kilidi kaldır'**
  String get lockRemove;

  /// No description provided for @lockRemoveAsk.
  ///
  /// In tr, this message translates to:
  /// **'Ayar kilidi kaldırılsın mı?'**
  String get lockRemoveAsk;

  /// No description provided for @lockLocalNote.
  ///
  /// In tr, this message translates to:
  /// **'{device} şu hesabı kilitledi: {names}'**
  String lockLocalNote(String device, String names);

  /// No description provided for @lockAskTitle.
  ///
  /// In tr, this message translates to:
  /// **'{device} bu bilgisayarın ayarlarını kilitlemek istiyor'**
  String lockAskTitle(String device);

  /// No description provided for @lockAskBody.
  ///
  /// In tr, this message translates to:
  /// **'Kilitlenecek hesap: {names}. Bu hesapta uzaktan kontrol ayarları ve eşleşmeler yalnız ebeveyn parolasıyla değişir.'**
  String lockAskBody(String names);

  /// No description provided for @lockFirstPassword.
  ///
  /// In tr, this message translates to:
  /// **'Önce bir ebeveyn parolası koyun. Windows yönetici parolanızdan farklı olsun.'**
  String get lockFirstPassword;

  /// No description provided for @lockNewPassword.
  ///
  /// In tr, this message translates to:
  /// **'Yeni ebeveyn parolası'**
  String get lockNewPassword;

  /// No description provided for @lockPasswordShort.
  ///
  /// In tr, this message translates to:
  /// **'Parola 4 ile 128 karakter arasında olmalı'**
  String get lockPasswordShort;

  /// No description provided for @lockNeedsParent.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar kilitli, ebeveyn parolası gerekli'**
  String get lockNeedsParent;

  /// No description provided for @lockElevationBody.
  ///
  /// In tr, this message translates to:
  /// **'Bu ayarları {device} kilitledi. Değiştirmek için ebeveyn parolasını girin.'**
  String lockElevationBody(String device);

  /// No description provided for @auditLockRemove.
  ///
  /// In tr, this message translates to:
  /// **'Ayar kilidini kaldırma'**
  String get auditLockRemove;

  /// No description provided for @auditWhyLockedSettings.
  ///
  /// In tr, this message translates to:
  /// **'Ayarlar kilitlendi'**
  String get auditWhyLockedSettings;

  /// No description provided for @quickKeys.
  ///
  /// In tr, this message translates to:
  /// **'Hızlı tuşlar'**
  String get quickKeys;

  /// No description provided for @quickKeysEdit.
  ///
  /// In tr, this message translates to:
  /// **'Düzenle'**
  String get quickKeysEdit;

  /// No description provided for @quickKeysReset.
  ///
  /// In tr, this message translates to:
  /// **'Varsayılana dön'**
  String get quickKeysReset;

  /// No description provided for @quickKeysCount.
  ///
  /// In tr, this message translates to:
  /// **'Kaç tuş görünsün?'**
  String get quickKeysCount;

  /// No description provided for @quickKeysHome.
  ///
  /// In tr, this message translates to:
  /// **'Ana sayfada'**
  String get quickKeysHome;

  /// No description provided for @quickKeysOthers.
  ///
  /// In tr, this message translates to:
  /// **'Diğerleri'**
  String get quickKeysOthers;

  /// No description provided for @quickKeysOthersHint.
  ///
  /// In tr, this message translates to:
  /// **'Artıya basınca son tuşun yerine geçer.'**
  String get quickKeysOthersHint;

  /// No description provided for @quickKeyUp.
  ///
  /// In tr, this message translates to:
  /// **'{name}, yukarı al'**
  String quickKeyUp(String name);

  /// No description provided for @quickKeyDown.
  ///
  /// In tr, this message translates to:
  /// **'{name}, aşağı al'**
  String quickKeyDown(String name);

  /// No description provided for @quickKeyAdd.
  ///
  /// In tr, this message translates to:
  /// **'{name}, ana sayfaya koy'**
  String quickKeyAdd(String name);

  /// Genel bakış'ta menüyü açan satır
  ///
  /// In tr, this message translates to:
  /// **'Bütün işlevler'**
  String get overviewAll;

  /// Genel bakış'ta kapalı duran ayrıntılar
  ///
  /// In tr, this message translates to:
  /// **'Sistem ve cihaz bilgisi'**
  String get overviewDetails;

  /// Alt menüde Dijital denge'nin kısa adı
  ///
  /// In tr, this message translates to:
  /// **'Denge'**
  String get navBalance;

  /// Dosyalar sekmesi, cihaz seçili değilken
  ///
  /// In tr, this message translates to:
  /// **'Hangi cihazın dosyalarına bakacaksınız?'**
  String get filesPickDevice;

  /// Dosyalar sekmesi, cihaz desteklemiyorken
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda dosyalara bakılamıyor.'**
  String get filesUnsupported;

  /// Denge sekmesi, eski sürümlü telefon seçiliyken
  ///
  /// In tr, this message translates to:
  /// **'Bu telefondaki sürümde Dijital denge yok. Orada uygulamayı güncelleyin.'**
  String get balancePhone;

  /// Denge sekmesi, eski sürümlü bilgisayarda
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayardaki sürümde Dijital denge yok. Orada uygulamayı güncelleyin.'**
  String get balanceOld;

  /// Ayarlar'daki Bu cihaz satırı
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme kodu ve durum'**
  String get thisDeviceHint;

  /// Telefon menüsü ve yan menü
  ///
  /// In tr, this message translates to:
  /// **'Tüm cihazlar'**
  String get allDevices;

  /// Telefon menüsü ve yan menü
  ///
  /// In tr, this message translates to:
  /// **'Diğer cihazlar'**
  String get otherDevices;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Ekranı aç'**
  String get openScreen;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Tek ekran'**
  String get screenOne;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'{n} monitör'**
  String screenMany(int n);

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'{quality} kalite'**
  String screenQualityOf(String quality);

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Göz at, indir, yükle'**
  String get overviewFiles;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Geri, ana ekran, kilit'**
  String get overviewKeys;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Kapat, uyku, kilitle'**
  String get overviewPower;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Ses düzeyi ve medya'**
  String get overviewAudio;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Cihaz'**
  String get deviceSection;

  /// Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'%{value}'**
  String percentValue(int value);

  /// PC yan menüsü
  ///
  /// In tr, this message translates to:
  /// **'Yan menüyü aç, Ctrl+B'**
  String get sideMenuShow;

  /// PC yan menüsü
  ///
  /// In tr, this message translates to:
  /// **'Yan menüyü kapat, Ctrl+B'**
  String get sideMenuHide;

  /// PC Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'Tümü'**
  String get showAll;

  /// PC Genel bakış
  ///
  /// In tr, this message translates to:
  /// **'{free} boş'**
  String diskFree(String free);

  /// İşlemler tablosu
  ///
  /// In tr, this message translates to:
  /// **'Ad'**
  String get columnName;

  /// İşlemler tablosu
  ///
  /// In tr, this message translates to:
  /// **'PID'**
  String get columnPid;

  /// İşlemler tablosu
  ///
  /// In tr, this message translates to:
  /// **'{column} sütununa göre sırala'**
  String sortBy(String column);

  /// İşlemler tablosu
  ///
  /// In tr, this message translates to:
  /// **'{name}: Sonlandır'**
  String killNamed(String name);

  /// Cihazlar sayfası: ağda bulunan cihazı eşleştirme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Eşleştir'**
  String get pairAction;

  /// Cihazlar sayfası: ağda bulunan cihazı eşleştirme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'{name}: Eşleştir'**
  String pairNamed(String name);

  /// Cihazlar sayfası: ağda bulunan cihazı eşleştirme düğmesi
  ///
  /// In tr, this message translates to:
  /// **'{name}: {section}'**
  String openSectionOf(String name, String section);

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Genel'**
  String get appGeneral;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Bu kumandanın adı'**
  String get clientNameTitle;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Bağlandığınız cihazlarda bu adla görünürsünüz'**
  String get clientNameSubtitle;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Açılış sayfası'**
  String get startPageTitle;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Cihazlar'**
  String get startPageDevices;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Son cihaz'**
  String get startPageLast;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Dosyalar'**
  String get appFiles;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'İndirme klasörü'**
  String get downloadDirTitle;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'İndirilenler'**
  String get downloadDirDefault;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'İndirilenler\'e kaydet'**
  String get downloadDirReset;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Geri al'**
  String get downloadDirResetAction;

  /// Ayarlar - Uygulama
  ///
  /// In tr, this message translates to:
  /// **'Sıralama'**
  String get fileSortTitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Otomatik yeniden bağlan'**
  String get autoReconnectTitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Ağdaki cihazları bul'**
  String get discoveryTitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Kapalıyken yalnız eklediğiniz adresler kullanılır'**
  String get discoverySubtitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Mobil veride sor'**
  String get askMobileTitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Dosya aktarmadan önce sorar'**
  String get askMobileSubtitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Bu PC'**
  String get thisPcSection;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Bu telefon'**
  String get thisPhoneSection;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Adres'**
  String get addressTitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Port'**
  String get portTitle;

  /// Ayarlar - Bağlantı
  ///
  /// In tr, this message translates to:
  /// **'Ağ bağlantısı yok'**
  String get noNetwork;

  /// Aktarımda mobil veri onayı
  ///
  /// In tr, this message translates to:
  /// **'Mobil veri kullanılsın mı?'**
  String get mobileDataTitle;

  /// Aktarımda mobil veri onayı
  ///
  /// In tr, this message translates to:
  /// **'Aktarım mobil verinizi kullanabilir.'**
  String get mobileDataBody;

  /// Aktarımda mobil veri onayı
  ///
  /// In tr, this message translates to:
  /// **'Kullan'**
  String get mobileDataUse;

  /// Aktarımda mobil veri onayı
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get giveUp;

  /// Aktarımda mobil veri onayı
  ///
  /// In tr, this message translates to:
  /// **'Mobil veride bekletildi'**
  String get transferOnMobile;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Ekranı açarken'**
  String get screenOpening;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Varsayılan kalite'**
  String get defaultQuality;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Ekran kutusunda son görüntü'**
  String get lastFrameTitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Son izlediğiniz görüntü silik görünür. Uygulama kapanınca silinir.'**
  String get lastFrameHint;

  /// Ekran kutusu
  ///
  /// In tr, this message translates to:
  /// **'Son görüntü · {time}'**
  String lastFrameAt(String time);

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Tam ekran başlat'**
  String get startFullscreenTitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Kısayol tuşlarını göster'**
  String get showKeysTitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Ekranın altında Ctrl, Esc, F1 gibi tuşlar görünür'**
  String get showKeysSubtitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Yayın bilgisini göster'**
  String get showStatsTitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Kare hızı ve gecikme'**
  String get showStatsSubtitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Kontrol'**
  String get controlSection;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Klavyeyi bırakma tuşu'**
  String get releaseKeyTitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Basınca klavye yeniden bu PC\'de çalışır'**
  String get releaseKeySubtitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Sağ Ctrl'**
  String get releaseKeyValue;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Dokunma şekli'**
  String get touchModeTitle;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Doğrudan'**
  String get touchModeDirect;

  /// Ayarlar - Ekran ve kontrol
  ///
  /// In tr, this message translates to:
  /// **'Dokunmatik yüzey'**
  String get touchModeTouchpad;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ayarları'**
  String get deviceSettings;

  /// Ayarlar - Cihazlar: cihazın adres sayfası
  ///
  /// In tr, this message translates to:
  /// **'Adresler'**
  String get addressesTitle;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'{count} adres'**
  String addressCount(int count);

  /// Ayarlar - Cihazlar: önce denenen adres
  ///
  /// In tr, this message translates to:
  /// **'Son kullanılan'**
  String get addressLastUsed;

  /// Ayarlar - Cihazlar: adres türü
  ///
  /// In tr, this message translates to:
  /// **'Yerel ağ'**
  String get addressLan;

  /// Ayarlar - Cihazlar: adres türü
  ///
  /// In tr, this message translates to:
  /// **'VPN'**
  String get addressVpn;

  /// Ayarlar - Cihazlar: adres türü
  ///
  /// In tr, this message translates to:
  /// **'Diğer adres'**
  String get addressOther;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'{address} için seçenekler'**
  String addressMenu(String address);

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Adlandır'**
  String get addressRename;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Kopyala'**
  String get addressCopy;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Adres kopyalandı'**
  String get addressCopied;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Sil'**
  String get addressDelete;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Adresin adı'**
  String get addressNameTitle;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Örneğin Ev ya da Tailscale'**
  String get addressNameHint;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Yeni adres'**
  String get addressNew;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Bütün adresler birlikte denenir'**
  String get addressNewSubtitle;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Ekle'**
  String get addressAdd;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Geçerli bir IP adresi ya da ad girin'**
  String get addressInvalid;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Boş bırakılırsa 47800'**
  String get addressPortHelp;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz için'**
  String get forThisDevice;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Görünen ad'**
  String get displayNameTitle;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Boş bırakılırsa cihazın kendi adı kullanılır'**
  String get displayNameHint;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Ekran kalitesi'**
  String get deviceQualityTitle;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Varsayılan'**
  String get deviceQualityDefault;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Gizli dosyaları göster'**
  String get hiddenFilesTitle;

  /// Ayarlar - Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Yeniden kullanmak için eşleştirmeniz gerekir'**
  String get removeDeviceSubtitle;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş kumandalar'**
  String get pairedControllers;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Yeni kumanda'**
  String get newController;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'{name}: erişimi iptal et'**
  String revokeFor(String name);

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Gelişmiş izinler'**
  String get advancedPermissions;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Erişim ayarları'**
  String get accessSettings;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Kumandalar, yönetici onayı, gelişmiş izinler'**
  String get accessSettingsPcHint;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Arka plan hizmeti çalışıyor'**
  String get serviceRunning;

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'{count} eşleşmiş kumanda'**
  String pairedCount(int count);

  /// Bu cihaza erişim
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan kontrol'**
  String get remoteControlSection;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Sürüm'**
  String get aboutVersion;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Uygulama'**
  String get aboutApp;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Arka plan hizmeti'**
  String get aboutService;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Çalışıyor'**
  String get aboutServiceRunning;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Çalışmıyor'**
  String get aboutServiceStopped;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Yardım'**
  String get aboutHelp;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Yardım konuları'**
  String get helpTopics;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Tanılama günlüğü'**
  String get logExport;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Dosya bu PC\'de kalır, yönetici onayı istenir'**
  String get logExportHint;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Dışa aktar'**
  String get logExportAction;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Kurulu sürümde kullanılabilir'**
  String get logExportUnavailable;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Günlük kaydedildi: {path}'**
  String logExportDone(String path);

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Günlük kaydedilemedi. Bu PC\'de başka bir klasör seçin.'**
  String get logExportFailed;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Klasörde göster'**
  String get showInFolder;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Yasal'**
  String get aboutLegal;

  /// Ayarlar - Hakkında
  ///
  /// In tr, this message translates to:
  /// **'Açık kaynak lisansları'**
  String get licenses;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Eşleştirme'**
  String get helpPairing;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Yöneteceğiniz cihazda Ayarlar → Bu cihaz sayfasını açıp \"Yeni cihaz eşleştir\"e basın.'**
  String get helpPairing1;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Öteki cihazda \"Cihaz ekle\"yi seçip QR kodu tarayın ya da 6 haneli kodu girin.'**
  String get helpPairing2;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'İki ekrandaki kod aynıysa onaylayın. Değilse iptal edin, araya biri girmiş olabilir.'**
  String get helpPairing3;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı sorunları'**
  String get helpConnection;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Cihaz açık ve aynı ağda ya da VPN\'de olmalı. PC\'de Windows Ayarları → Ağ ve İnternet bölümünde ağ profili Özel olmalı.'**
  String get helpConnection1;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Cihaz listede yoksa adresiyle ekleyin. Adresi o cihazda Ayarlar → Bağlantı bölümünde bulursunuz, port 47800\'dür.'**
  String get helpConnection2;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Ev dışında Tailscale gibi bir VPN kullanın, VPN adresini Ayarlar → Cihazlar bölümünde ekleyin. Modemde port açmayın.'**
  String get helpConnection3;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Ekran ve klavye'**
  String get helpScreen;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Görüntüye tıklayınca klavye karşı PC\'ye geçer. Geri almak için Sağ Ctrl\'ye, o yoksa Ctrl+Alt+Shift+K\'ye basın.'**
  String get helpScreen1;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Win+L ve Ctrl+Alt+Del hep önünüzdeki PC\'de çalışır. Karşı PC için üst çubuktaki düğmeleri kullanın.'**
  String get helpScreen2;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Kilit ekranında ya da yönetici penceresinde görüntü gelmiyorsa \"Yönetici olarak bağlan\"ı kullanın.'**
  String get helpScreen3;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Dosyalar'**
  String get helpFiles;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Dosyaları iki yönde de aktarabilirsiniz. Hepsini Dosyalar → Aktarımlar\'da görürsünüz.'**
  String get helpFiles1;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koparsa aktarım sonra kaldığı yerden sürer. Mobil veride önce size sorulur.'**
  String get helpFiles2;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Telefondaki dosyalar için o telefonda \"Tüm dosyalara erişim\" iznini verin.'**
  String get helpFiles3;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Telefon izinleri'**
  String get helpPermissions;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Telefonu yönetmek için telefonda Ayarlar → Bu telefona erişim bölümünden uzaktan kontrolü açın.'**
  String get helpPermissions1;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'İzinler de aynı bölümdedir. Erişilebilirlik izni geri, ana ekran ve kilitleme tuşları içindir, ekranınızı okumaz.'**
  String get helpPermissions2;

  /// Yardım
  ///
  /// In tr, this message translates to:
  /// **'Ekran kapanınca bağlantı kopuyorsa \"Pil kısıtlamasından muaf\" iznini verin.'**
  String get helpPermissions3;

  /// Klasör seçme penceresinin başlığı
  ///
  /// In tr, this message translates to:
  /// **'Klasör seçin'**
  String get pickFolder;

  /// Canlı ekran - uygulamalar paneli
  ///
  /// In tr, this message translates to:
  /// **'Uygulamaları gizle'**
  String get screenAppsHide;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar başındaki kişiyle yazışma'**
  String get overviewMessages;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Mesajlar'**
  String get sectionMessages;

  /// Canlı ekran - mesajlar paneli
  ///
  /// In tr, this message translates to:
  /// **'Mesajları gizle'**
  String get messagesHide;

  /// Ekran sayfası: yayından önce
  ///
  /// In tr, this message translates to:
  /// **'Önce mesaj gönder'**
  String get messagesFirst;

  /// Mesajlaşma, telefon
  ///
  /// In tr, this message translates to:
  /// **'Uygulama kapalıyken mesaj gelirse bildirim almazsınız.'**
  String get messagesNotifyOffer;

  /// Mesajlaşma, telefon
  ///
  /// In tr, this message translates to:
  /// **'Bildirimleri aç'**
  String get messagesNotifyOn;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Daha eski mesajlar'**
  String get messagesOlder;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Henüz mesaj yok'**
  String get messagesEmpty;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Mesaj yazın'**
  String get messagesHint;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Gönder'**
  String get messagesSend;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Gönderilmeyi bekliyor'**
  String get messagesWaiting;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Gönderilemedi'**
  String get messagesFailed;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Gönderildi'**
  String get messagesSent;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Okundu'**
  String get messagesRead;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Mesajı sil'**
  String get messagesDiscard;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş cihaz yok'**
  String get messagesNoDevice;

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'{n} okunmamış'**
  String messagesUnread(int n);

  /// Mesajlaşma
  ///
  /// In tr, this message translates to:
  /// **'Mesaj gönderildi'**
  String get auditMessage;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme'**
  String get sectionCall;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar başındaki kişiyle konuşma'**
  String get overviewCall;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki kişi kabul edince başlar.'**
  String get callHint;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Ses al'**
  String get callReceive;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın mikrofonu açılır, karşıyı duyarsınız'**
  String get callReceiveHint;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Ses gönder'**
  String get callSend;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofonunuz açılır, sesiniz bilgisayardan duyulur'**
  String get callSendHint;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme iste'**
  String get callRequest;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda kabul bekleniyor'**
  String get callAsking;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Kabul edildi, görüşme açılıyor'**
  String get callOpening;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bağlanıyor'**
  String get callConnecting;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme sürüyor'**
  String get callActive;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Vazgeç'**
  String get callCancel;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşmeyi bitir'**
  String get callEnd;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın mikrofonunu kapat'**
  String get callStopReceive;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofonumu kapat'**
  String get callStopSend;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofonu kapat'**
  String get callPcStopMic;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Karşının sesini kapat'**
  String get callPcStopSound;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofonunuz açık, {name} sizi duyuyor'**
  String callPcMicOn(String name);

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofonunuz kapalı'**
  String get callPcMicOff;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'{name} adlı cihazın sesini duyuyorsunuz'**
  String callPcSoundOn(String name);

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'{name} ile görüşme'**
  String callPcTitle(String name);

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'{name} ile görüşme sürüyor'**
  String callOther(String name);

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda kabul edilmedi'**
  String get callEndRejected;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda yanıt verilmedi'**
  String get callEndTimeout;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın ekranı kilitli olduğu için görüşme yapılamadı'**
  String get callEndLocked;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme bilgisayarda bitirildi'**
  String get callEndUser;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme bitti'**
  String get callEndAdmin;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda görüşme uyarısı gösterilemediği için görüşme başlamadı'**
  String get callEndIndicator;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki görüşme uyarısı kapandığı için görüşme bitti'**
  String get callEndIndicatorLost;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda Uzaktan Kontrol uygulaması açılamadı'**
  String get callEndNoApp;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki uygulama kapandığı için görüşme bitti'**
  String get callEndAppClosed;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofon ya da kamera açılamadı. Takılı olduğuna ve izin verildiğine bakın.'**
  String get callEndMedia;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kurulamadı. İki cihazın aynı ağda olduğuna bakın.'**
  String get callEndConnect;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptuğu için görüşme bitti'**
  String get callEndConnection;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu kapandığı için görüşme bitti'**
  String get callEndAdminMode;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme bitti'**
  String get callEndOther;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Ses göndermek için telefonda mikrofon izni verin'**
  String get callMicDenied;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'{n} saniye sonra yeniden isteyebilirsiniz.'**
  String callCooldown(int n);

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme istendi'**
  String get auditCallRequest;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme bilgisayarda kabul edildi'**
  String get auditCallAccept;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşmede ortam kapatıldı'**
  String get auditCallClose;

  /// Görüşme (4.0)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme bitti'**
  String get auditCallEnd;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın kamerası açılır, karşıyı görürsünüz'**
  String get callVideoReceiveHint;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Görüntü al'**
  String get callVideoReceive;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Görüntü gönder'**
  String get callVideoSend;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kameranız açılır, bilgisayarda görünürsünüz'**
  String get callVideoSendHint;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın kamerasını kapat'**
  String get callStopSee;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kameramı kapat'**
  String get callStopShow;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kamerayı kapat'**
  String get callPcStopCam;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Karşının görüntüsünü kapat'**
  String get callPcStopVideo;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kameranız açık, {name} sizi görüyor'**
  String callPcCamOn(String name);

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Ön / arka kamera'**
  String get callFlip;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kamera seç'**
  String get callPickCamera;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kendi kameranız'**
  String get callOwnVideo;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'{name} kamerası'**
  String callOtherVideo(String name);

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Görüntü bekleniyor'**
  String get callVideoWaiting;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda kabul edilmedi: {media}'**
  String callDeclined(String media);

  /// Sorulmadan eklenen ortamlar
  ///
  /// In tr, this message translates to:
  /// **'{n} saniye sonra açılacak: {media}'**
  String callAddingSoon(int n, String media);

  /// Günlük
  ///
  /// In tr, this message translates to:
  /// **'Görüşmeye sorulmadan eklendi'**
  String get auditCallAddDirect;

  /// Görüşme sırasında ekleme (4.2)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda kabul bekleniyor: {media}'**
  String callAdding(String media);

  /// Canlı ekrandaki görüşme kutusu (4.2)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme seçenekleri'**
  String get callOpenPanel;

  /// Canlı ekrandaki görüşme paneli (4.2)
  ///
  /// In tr, this message translates to:
  /// **'Görüşme seçeneklerini gizle'**
  String get callHidePanel;

  /// Görüşme sırasında ekleme (4.2)
  ///
  /// In tr, this message translates to:
  /// **'Görüşmeye ortam ekleme isteği'**
  String get auditCallAdd;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'{media} açılamadı. Bağlı olduğuna ve başka bir uygulamada kullanılmadığına bakın.'**
  String callFailed(String media);

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Görüntü göndermek için telefonda kamera izni verin'**
  String get callCameraDenied;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kameranız şu an bilgisayara görüntü gönderiyor. Önce \"Telefonu kamera yap\"ı durdurun.'**
  String get callCameraBusy;

  /// Görüntülü görüşme (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kamera değiştirilemedi'**
  String get callCameraFailed;

  /// Telefonu kamera yap (4.1)
  ///
  /// In tr, this message translates to:
  /// **'Kameranız görüşmede kullanılıyor. Önce görüşmeyi bitirin.'**
  String get cameraInCall;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Uygulamalar'**
  String get sectionApps;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Uygulama veya pencere ara'**
  String get searchApps;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Açık'**
  String get openWindowsHeader;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Sabitlenenler'**
  String get pinnedAppsHeader;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Tüm uygulamalar'**
  String get allAppsHeader;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'PC\'deki uygulamalar taranıyor…'**
  String get appsScanning;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Uygulama bulunamadı'**
  String get noApps;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Eşleşen uygulama ya da pencere yok'**
  String get noMatchingApp;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Açık pencere yok'**
  String get noOpenWindows;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Önde'**
  String get windowActive;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Simge durumunda'**
  String get windowMinimized;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{name} uygulamasını aç'**
  String launchApp(String name);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{name} açılıyor'**
  String appLaunching(String name);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{title} penceresine geç'**
  String switchToWindow(String title);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{title} öne getirildi'**
  String windowActivated(String title);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{title} penceresini kapat'**
  String closeWindow(String title);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{title} hâlâ açık, PC\'de bir soru bekliyor olabilir'**
  String windowStillOpen(String title);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{name} uygulamasını sabitle'**
  String pinApp(String name);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{name} sabitlemesini kaldır'**
  String unpinApp(String name);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'En çok {count} uygulama sabitlenebilir'**
  String pinLimit(int count);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'Aç, pencerelere geç, işlemleri gör'**
  String get overviewApps;

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{count} açık'**
  String overviewWindows(int count);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{title} artık açık değil'**
  String windowGone(String title);

  /// Uygulamalar
  ///
  /// In tr, this message translates to:
  /// **'{name} artık PC\'de yok, liste yenileniyor'**
  String appGone(String name);

  /// Pano (Faz 11)
  ///
  /// In tr, this message translates to:
  /// **'Pano'**
  String get clipboardTitle;

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Panoyu eşitle: {device}'**
  String clipboardAuto(String device);

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda kopyaladığınız metin bu telefona gelir. Telefondaki metin, uygulama açıkken bilgisayara gider.'**
  String get clipboardHintPhone;

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Bir cihazda kopyaladığınız metin öbürüne de kopyalanır.'**
  String get clipboardHintPc;

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Bu PC\'de kopyaladığınız metin telefona da gider.'**
  String get clipboardHintToPhone;

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazla kapalı'**
  String get clipboardAutoOff;

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Son: {time} · {device} cihazına gönderildi'**
  String clipboardLastSent(String time, String device);

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Son: {time} · {device} cihazından alındı'**
  String clipboardLastReceived(String time, String device);

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Son: {time} · Gizli metin gönderilmedi'**
  String clipboardLastSensitive(String time);

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Son: {time} · Metin çok uzun olduğu için gönderilmedi'**
  String clipboardLastTooLarge(String time);

  /// Pano eşitleme (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Son: {time} · Aktarılamadı'**
  String clipboardLastFailed(String time);

  /// Açılışta başlatma
  ///
  /// In tr, this message translates to:
  /// **'Önce bir telefonla pano eşitlemeyi ya da bildirimleri açın'**
  String get startWithWindowsNeedsMirror;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda Ayarlar → Bu PC\'ye erişim bölümünden sürücüyü kurun. Bilgisayarı yeniden başlatıp yeniden denetleyin.'**
  String get padDriverMissingHint;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Oyun kolu'**
  String get padSetupGroup;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Oyun kolu sürücüsü'**
  String get padSetupTitle;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Telefonu oyun kolu olarak kullanmak için gerekir.'**
  String get padSetupHint;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Kurulu'**
  String get padSetupInstalled;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Kuruldu. Kullanmak için bilgisayarı yeniden başlatın.'**
  String get padSetupRestart;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Kur'**
  String get padSetupAction;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Yeniden dene'**
  String get padSetupRetry;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Windows yönetici onayı bekleniyor…'**
  String get padSetupWaiting;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'İndiriliyor: %{percent}'**
  String padSetupDownloading(int percent);

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Kuruluyor… Klavye ve fare kısa süre kopabilir.'**
  String get padSetupInstalling;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Oyun kolu sürücüsü kurulsun mu?'**
  String get padSetupConfirmTitle;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'İki program resmî sayfalarından indirilip kurulur:\n\n• usbip-win2 0.9.8.1, BSD-2-Clause\n• VIIPER 0.10.1, GPL-3.0\n\nAçık dosyalarınızı önce kaydedin. Klavye, fare ve disk kısa süre kopabilir, sonunda bilgisayarı yeniden başlatmanız gerekir.\n\nSürücü nadiren mavi ekrana yol açabilir. Önce bir geri yükleme noktası oluşturun.'**
  String get padSetupConfirmBody;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Yönetici onayı verilmedi, hiçbir şey kurulmadı.'**
  String get padSetupCancelled;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'İndirilemedi. İnternet bağlantınıza bakıp yeniden deneyin.'**
  String get padSetupOffline;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'İndirilen dosya güvenlik kontrolünden geçmedi, kurulmadı.'**
  String get padSetupUntrusted;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Sürücü kurulamadı. Bilgisayarı yeniden başlatıp yeniden deneyin.'**
  String get padSetupInstallerFailed;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Başka bir sürücü kurulumu sürüyor. Bitince yeniden deneyin.'**
  String get padSetupBusy;

  /// Oyun kolu sürücüsü kurulumu (ADR-0044)
  ///
  /// In tr, this message translates to:
  /// **'Sürücü kurulamadı.'**
  String get padSetupFailed;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayara gönder'**
  String get sendTextTitle;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Metin hangi bilgisayara gitsin?'**
  String get sendTextPick;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'{device} bilgisayarına gönderiliyor…'**
  String sendTextSending(String device);

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'{device} panosuna kopyalandı'**
  String sendTextSent(String device);

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş bilgisayar yok. Önce bilgisayarınızı eşleştirin.'**
  String get sendTextNoPc;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Gönderilecek metin yok.'**
  String get sendTextEmpty;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Metin çok uzun.'**
  String get sendTextTooLarge;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Başka bilgisayar'**
  String get sendTextOther;

  /// Bilgisayara gönder (ADR-0043)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki uygulama eski. Güncelleyip yeniden deneyin.'**
  String get sendTextOldAgent;

  /// Pano (Faz 11)
  ///
  /// In tr, this message translates to:
  /// **'Karşı cihazda Pano paylaşımı kapalı'**
  String get clipboardRemoteOff;

  /// Pano (Faz 11)
  ///
  /// In tr, this message translates to:
  /// **'Pano paylaşımı'**
  String get allowClipboard;

  /// Pano (Faz 11)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş cihazlar bu PC\'de kopyaladığınız metni alabilir, buraya metin gönderebilir'**
  String get allowClipboardHint;

  /// Pano (Faz 11)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş cihazlar bu telefonun panosuna metin yazabilir'**
  String get allowClipboardPhoneHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Bildirimler'**
  String get sectionNotifications;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Telefondaki bildirimler'**
  String get overviewNotifications;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Bildirimleri bu PC\'de göster'**
  String get mirrorSwitch;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Telefonun bildirimleri burada da çıkar'**
  String get mirrorSwitchHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Kapalıyken telefondan hiçbir bildirim alınmaz.'**
  String get mirrorOffHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda açık bildirim yok'**
  String get noNotifications;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda bildirim paylaşımı kapalı. Telefonda Ayarlar → Bu telefona erişim bölümünden açın.'**
  String get notificationsNoPermission;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Telefondaki uygulama bunu desteklemiyor. Uygulamayı güncelleyin.'**
  String get notificationsUnsupported;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Kapat: {title}'**
  String dismissNotification(String title);

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Bu bildirim uzaktan kapatılamaz'**
  String get notificationNotClearable;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'{count} yeni bildirim'**
  String newNotifications(int count);

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Yeni bildirim · {device}'**
  String newNotificationFrom(String device);

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Bildirimler'**
  String get notificationSettings;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Uyarıda içeriği gizle'**
  String get hideNotificationContent;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Windows uyarısında yalnız uygulama adı görünür'**
  String get hideNotificationContentHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Windows açılınca başlat'**
  String get startWithWindows;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Pencere açılmadan, saatin yanında başlar'**
  String get startWithWindowsHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Bildirim paylaşımı'**
  String get allowNotifications;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş bilgisayarlar bu telefonun bildirimlerini görür ve kapatabilir. Mesaj ve banka bildirimleri de görünür.'**
  String get allowNotificationsHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Android bildirim erişimi gerekli'**
  String get notificationAccessNeeded;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Açılan ekranda Uzaktan Kontrol\'e izin verin. \"Kısıtlanmış ayar\" yazarsa uygulama bilgisinde üç noktadan kısıtlı ayarlara izin verin.'**
  String get notificationAccessNeededHint;

  /// Bildirimler (Faz 12)
  ///
  /// In tr, this message translates to:
  /// **'Bildirimi gönderilen uygulamalar'**
  String get notificationAppsTitle;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Oyun kolu'**
  String get sectionGamepad;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Telefonu kol olarak kullan'**
  String get overviewGamepad;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kolu aç'**
  String get padOpen;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kol sürücüsü hazır'**
  String get padDriverReady;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'PC\'de kol sürücüsü kurulu değil'**
  String get padDriverMissing;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kol sürücüsü çalışmadı'**
  String get padDriverError;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'PC\'yi yeniden başlatıp yeniden deneyin. Düzelmezse sürücüyü kaldırıp yeniden kurun.'**
  String get padDriverErrorHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'VIIPER ağdaki başka cihazlara açık çalışıyor. PC\'de VIIPER\'ı kapatın, gerekince kendiliğinden açılır.'**
  String get padDriverExposed;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'PC\'de oturum açık değil. Oturum açıp yeniden deneyin.'**
  String get padDriverNoSession;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bu PC\'deki sürüm oyun kolunu desteklemiyor. PC\'yi güncelleyin.'**
  String get padUnsupported;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'PC\'ye en çok {max} kol bağlanır. Başka bir telefondaki kolu kapatın.'**
  String padLimit(int max);

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Yeniden denetle'**
  String get padCheckAgain;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Hazır düzenler'**
  String get padProfiles;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Benim düzenlerim'**
  String get padMine;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Hazır bir düzeni kopyalayıp düğmeleri istediğiniz gibi yerleştirin.'**
  String get padMineEmpty;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Seçili düzeni kopyala'**
  String get padCopy;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Yeni düzen'**
  String get padCopyTitle;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Oyunun adını yazabilirsiniz.'**
  String get padCopyHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Düzenle'**
  String get padEdit;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Sil'**
  String get padDelete;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'{name} silinsin mi?'**
  String padDeleteTitle(String name);

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Düzen bu telefondan silinir.'**
  String get padDeleteBody;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'{name} seçenekleri'**
  String padMore(String name);

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Genel'**
  String get padGeneral;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bütün düğmeler'**
  String get padGeneralHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Yarış'**
  String get padRace;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Telefonu direksiyon gibi eğin'**
  String get padRaceHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Nişancı'**
  String get padShooter;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'LT basılıyken telefonu çevirerek nişan alın'**
  String get padShooterHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Uçuş'**
  String get padFlight;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Eğerek yönlendirin, gaz kolu bıraktığınız yerde kalır'**
  String get padFlightHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Dövüş / klasik'**
  String get padFight;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Büyük yön tuşları ve altı büyük düğme'**
  String get padFightHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Titreşim'**
  String get padVibration;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bazı çevrim içi oyunlar sanal kolu hile sayıp hesabınızı kapatabilir. Emin değilseniz çevrim içi oyunlarda kullanmayın.'**
  String get padOnlineWarning;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bağlanıyor…'**
  String get padConnecting;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu, yeniden deneniyor…'**
  String get padInterrupted;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'{n}. oyuncu'**
  String padPlayer(int n);

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bağlı'**
  String get padConnected;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Uygulama arka plana geçtiği için kol kapatıldı.'**
  String get padStoppedPaused;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kol bu telefonda yeniden açıldığı için kapandı.'**
  String get padStoppedReplaced;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'PC ile bağlantı kurulamadı. Telefon ve PC aynı ağda mı?'**
  String get padStoppedIce;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kol sürücüsü PC\'de durdu.'**
  String get padStoppedDriver;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kol kapandı.'**
  String get padStopped;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kol menüsü'**
  String get padMenu;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Oyuna dön'**
  String get padResume;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kolu kapat'**
  String get padClose;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Ortala'**
  String get padCenter;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonda hareket algılayıcısı yok. Dokunmatik çubuğu kullanın.'**
  String get padNoMotion;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Sol çubuk'**
  String get padStickLeft;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Sağ çubuk'**
  String get padStickRight;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Yön tuşları'**
  String get padDpad;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Gaz'**
  String get padGas;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Fren'**
  String get padBrake;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Gaz kolu'**
  String get padThrottle;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Ana düğme'**
  String get padGuide;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'L3, sol çubuğa basma'**
  String get padButtonL3;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'R3, sağ çubuğa basma'**
  String get padButtonR3;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Düzenlenen parça'**
  String get padEditorPart;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'{name}, gizli'**
  String padHiddenPart(String name);

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Küçült'**
  String get padSmaller;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Büyüt'**
  String get padLarger;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Sola taşı'**
  String get padLeft;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Sağa taşı'**
  String get padRight;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Yukarı taşı'**
  String get padUp;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Aşağı taşı'**
  String get padDown;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Gizle'**
  String get padHide;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Göster'**
  String get padShow;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Geri al'**
  String get padUndo;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'İlk hâline döndür'**
  String get padReset;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Düzen ayarları'**
  String get padSettings;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Düzen kaydedildi.'**
  String get padSaved;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Değişiklikler kaydedilmedi'**
  String get padDiscardTitle;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Çıkarsanız yaptığınız değişiklikler silinir.'**
  String get padDiscardBody;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kaydetmeden çık'**
  String get padDiscard;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Saydamlık'**
  String get padOpacity;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Çubuk hassasiyeti'**
  String get padStickSens;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'En büyük eğim'**
  String get padTiltMax;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'{n}°'**
  String padDegrees(int n);

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Yatay nişan hassasiyeti'**
  String get padGyroSensX;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Dikey nişan hassasiyeti'**
  String get padGyroSensY;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Nişan her zaman açık'**
  String get padGyroAlways;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Kapalıyken nişan yalnız LT\'ye basınca çalışır'**
  String get padGyroAlwaysHint;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Dikey ekseni ters çevir'**
  String get padInvertY;

  /// Oyun kolu
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get padDone;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth ile kumanda'**
  String get btTitle;

  /// Cihaz ekle
  ///
  /// In tr, this message translates to:
  /// **'Yalnız Bluetooth ile ekle'**
  String get btAddEntry;

  /// Cihaz ekle
  ///
  /// In tr, this message translates to:
  /// **'Fare, klavye ve oyun kolu çalışır, bilgisayara kurulum gerekmez'**
  String get btAddEntryHint;

  /// Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Yalnız Bluetooth\'la eşli bilgisayarlar'**
  String get btOnlySection;

  /// Cihazlar
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth · fare, klavye ve oyun kolu'**
  String get btOnlyHint;

  /// Bilgisayara ulaşılamıyor
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth ile kullanın'**
  String get btFallback;

  /// Bilgisayara ulaşılamıyor
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar yakındaysa fare, klavye ve oyun kolu Wi-Fi olmadan da çalışır.'**
  String get btFallbackHint;

  /// Fare ve klavye
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth ile kullan'**
  String get useBluetooth;

  /// Fare ve klavye
  ///
  /// In tr, this message translates to:
  /// **'Fare ve klavye'**
  String get sectionInput;

  /// Fare ve klavye
  ///
  /// In tr, this message translates to:
  /// **'Dokunmatik yüzey ve yazı'**
  String get overviewInput;

  /// Fare ve klavye
  ///
  /// In tr, this message translates to:
  /// **'Windows bunu kabul etmedi. Kilit ekranında ve yönetici sorusunda çalışmaz.'**
  String get inputBlocked;

  /// Fare ve klavye
  ///
  /// In tr, this message translates to:
  /// **'Çalışmıyor mu?'**
  String get inputNotWorking;

  /// Fare ve klavye
  ///
  /// In tr, this message translates to:
  /// **'Kilit ekranında ve yönetici pencerelerinde çalışmaz. Oralar için telefonu Bluetooth\'tan bağlayın.'**
  String get inputNetHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth hazırlanıyor…'**
  String get btStarting;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bu telefon Bluetooth klavye olamıyor'**
  String get btUnsupported;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bu özelliği telefonun üreticisi kapatmış. Bilgisayarı Wi-Fi üzerinden yönetebilirsiniz.'**
  String get btUnsupportedHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth izni gerekli'**
  String get btPermission;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayara bağlanmak için “Yakındaki cihazlar” iznini verin. Konumunuz istenmez.'**
  String get btPermissionHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'İzin ver'**
  String get btPermissionButton;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth kapalı'**
  String get btOff;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bu sayfa için telefonun Bluetooth\'unu açın.'**
  String get btOffHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth\'u aç'**
  String get btOffButton;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth klavye açılamadı'**
  String get btFailed;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Telefonu klavye olarak kullanan başka bir uygulama varsa kapatıp yeniden deneyin.'**
  String get btFailedHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'{name} bağlanıyor…'**
  String btConnecting(String name);

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bağlı: {name}'**
  String btConnected(String name);

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bağlantıyı kes'**
  String get btDisconnect;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'{name} bilgisayarına bağlan'**
  String btConnectLast(String name);

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bağlanılamadı'**
  String get btConnectFailed;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar açık ve yakında, Bluetooth\'u açık olmalı. Olmazsa aşağıdaki adımlarla yeniden ekleyin.'**
  String get btConnectFailedHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar telefonu klavye olarak tanımıyor'**
  String get btRefused;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar bağlantıyı kabul etmedi. Eşlemeyi iki tarafta da silip aşağıdaki adımlarla yeniden ekleyin.'**
  String get btRefusedHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu'**
  String get btLost;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar uzaklaşmış, uyumuş ya da kapanmış olabilir.'**
  String get btLostHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'{name} bağlandı'**
  String btPending(String name);

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Tuşlar ve fare bu cihaza gitsin mi?'**
  String get btPendingHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Evet, kullan'**
  String get btPendingYes;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Hayır, bağlantıyı kes'**
  String get btPendingNo;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Eşlenmiş bilgisayarlar'**
  String get btComputers;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Diğer eşlenmiş cihazlar'**
  String get btOthers;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Diğer eşlenmiş cihazları göster'**
  String get btShowOthers;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Telefonla eşlenmiş bilgisayar yok. Aşağıdaki adımlarla ekleyin.'**
  String get btNoComputers;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Adsız cihaz'**
  String get btUnnamed;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar ekle'**
  String get btAdd;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Eşleme bitene kadar bu sayfayı kapatmayın.'**
  String get btAddOld;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'1. Bilgisayar daha önce eşlendiyse eşlemeyi iki tarafta da silin.'**
  String get btAdd1;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'2. Telefonu görünür yapın ve bu sayfada kalın.'**
  String get btAdd2;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'3. Windows\'ta Ayarlar → Bluetooth ve cihazlar → Cihaz ekle → Bluetooth\'u açıp bu telefonu seçin.'**
  String get btAdd3;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'4. İki ekrandaki kod aynıysa iki tarafta da onaylayın.'**
  String get btAdd4;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Telefonu görünür yap'**
  String get btDiscoverable;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth ayarları'**
  String get btSettings;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Uygulamadaki izinler burada geçmez. Erişimi kaldırmak için telefonu Windows\'un Bluetooth cihazlarından silin.'**
  String get btSafety;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Fare'**
  String get btMouse;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Klavye'**
  String get btKeyboard;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Kol'**
  String get btPad;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Dokunmatik yüzey'**
  String get btTouchpad;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Dokunma: sol tık\nİki parmakla dokunma: sağ tık\nİki parmakla sürükleme: kaydırma'**
  String get btTouchpadHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Sol tık'**
  String get btLeft;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Sağ tık'**
  String get btRight;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Yazmak için dokunun'**
  String get btTypeLabel;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Yazdıklarınız hemen bilgisayara gider, burada görünmez.'**
  String get btTypeHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bu klavye düzeninde yazılamadı: {chars}'**
  String btMissing(String chars);

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Sil'**
  String get btBackspace;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Enter'**
  String get btEnter;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın klavye düzeni'**
  String get btLayout;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Windows\'taki düzenle aynı olsun, yoksa yanlış harf çıkar.'**
  String get btLayoutHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Türkçe Q'**
  String get btLayoutTr;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'İngilizce (ABD)'**
  String get btLayoutUs;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Oyun bu kolu görmezse Steam\'de Steam Input\'u açın. Titreşim için Wi-Fi kolunu kullanın.'**
  String get btPadHint;

  /// Bluetooth ile kumanda
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth bağlantısı koptu.'**
  String get btPadStopped;

  /// Dosya açma
  ///
  /// In tr, this message translates to:
  /// **'Program dosyaları burada açılmaz. İndirebilirsiniz.'**
  String get viewerBlocked;

  /// Dosya açma
  ///
  /// In tr, this message translates to:
  /// **'Dosya açılıyor…'**
  String get viewerLoading;

  /// No description provided for @viewerStreaming.
  ///
  /// In tr, this message translates to:
  /// **'Arka planda iniyor, {progress}'**
  String viewerStreaming(String progress);

  /// No description provided for @viewerUnsaved.
  ///
  /// In tr, this message translates to:
  /// **'Yer az olduğu için kaydedilmeden oynatılıyor'**
  String get viewerUnsaved;

  /// Dosya açma
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda dosyayı açacak uygulama bulunamadı.'**
  String get viewerNoApp;

  /// Dosya açma
  ///
  /// In tr, this message translates to:
  /// **'Oynat'**
  String get viewerPlay;

  /// Dosya açma
  ///
  /// In tr, this message translates to:
  /// **'Duraklat'**
  String get viewerPause;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Kısayollar'**
  String get sectionShortcuts;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Tek dokunuşla uygulama, medya, kilit'**
  String get overviewShortcuts;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sesi aç/kapat'**
  String get shortcutMute;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sesi azalt'**
  String get shortcutVolumeDown;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sesi artır'**
  String get shortcutVolumeUp;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Ekle'**
  String get shortcutAdd;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Düzenle'**
  String get shortcutEdit;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Bitti'**
  String get shortcutDone;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Hazır düzene dön'**
  String get shortcutReset;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Kaldır'**
  String get shortcutRemove;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Kısayol yok. Düzenle ile ekleyin.'**
  String get shortcutsEmpty;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Eylem'**
  String get shortcutKindAction;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Uygulama'**
  String get shortcutKindApp;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Tuşlar'**
  String get shortcutKindKeys;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Tuş'**
  String get shortcutKey;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Ad'**
  String get shortcutName;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Tuşlar bilgisayarda öndeki pencereye gider. Yönetici pencerelerinde çalışmaz.'**
  String get shortcutKeysNote;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sayfa ekle'**
  String get shortcutPageAdd;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sayfayı adlandır'**
  String get shortcutPageRename;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sayfayı kaldır'**
  String get shortcutPageRemove;

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'“{name}” sayfası ve düğmeleri kaldırılsın mı?'**
  String shortcutPageRemoveTitle(String name);

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Sayfa {n}'**
  String shortcutPageNumber(int n);

  /// Kısayol paneli
  ///
  /// In tr, this message translates to:
  /// **'Simge {n}'**
  String shortcutIcon(int n);

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın sesi'**
  String get pcAudioTitle;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda çalan sesi bu telefondan dinleyin'**
  String get pcAudioHint;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bağlanıyor… Bilgisayarda izin sorulursa orada onaylayın'**
  String get pcAudioConnecting;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonda çalıyor'**
  String get pcAudioPlaying;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu, yeniden deneniyor…'**
  String get pcAudioReconnecting;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda izin verilmedi'**
  String get pcAudioDenied;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın sesi en çok üç cihazda dinlenebilir'**
  String get pcAudioBusy;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda açık oturum yok'**
  String get pcAudioNoSession;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın sesi alınamadı'**
  String get pcAudioFailed;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Sesi sormadan dinleme'**
  String get allowAudio;

  /// Ayar (ADR-0116)
  ///
  /// In tr, this message translates to:
  /// **'Sormadan görüşme'**
  String get allowDirectCall;

  /// Ayar (ADR-0116)
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu açıkken istenen görüşme 5 saniye sonra kendiliğinden başlar. Ekranın üstünde görüşme uyarısı ve Bitir düğmesi görünür.'**
  String get allowDirectCallHint;

  /// Sorulmadan başlayan görüşmenin düğmesi
  ///
  /// In tr, this message translates to:
  /// **'Görüşmeyi başlat'**
  String get callStart;

  /// Sorulmadan başlayan görüşmenin açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Sorulmadan başlar. Bilgisayarda görüşme uyarısı görünür.'**
  String get callStartHint;

  /// Geri sayım sürerken durum
  ///
  /// In tr, this message translates to:
  /// **'{n} saniye sonra başlıyor'**
  String callStarting(int n);

  /// Günlük
  ///
  /// In tr, this message translates to:
  /// **'Görüşme sorulmadan başladı'**
  String get auditCallDirect;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Kapalıyken biri bu PC\'nin sesini dinlemek isterse size sorulur'**
  String get allowAudioHint;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Gecikme'**
  String get pcAudioDelay;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Ses kesiliyorsa Kesintisiz\'i, video izliyorsanız Az\'ı seçin'**
  String get pcAudioDelayHint;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Az'**
  String get pcAudioDelayLow;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Dengeli'**
  String get pcAudioDelayBalanced;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Kesintisiz'**
  String get pcAudioDelaySmooth;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Az veri kullan'**
  String get pcAudioLow;

  /// Bilgisayarın sesi (1.6)
  ///
  /// In tr, this message translates to:
  /// **'Ses kalitesi düşer, saatte 700 yerine 170 MB harcar'**
  String get pcAudioLowHint;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Sunum'**
  String get sectionPresentation;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Slayt geçişi, süre sayacı'**
  String get overviewPresentation;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Baştan başlat'**
  String get presentationStart;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Buradan başlat'**
  String get presentationStartHere;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Ekranı karart'**
  String get presentationBlack;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Bitir'**
  String get presentationEnd;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Önceki'**
  String get presentationPrevious;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Sonraki'**
  String get presentationNext;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Sayacı başlat'**
  String get timerStart;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Sayacı duraklat'**
  String get timerPause;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Sayacı sıfırla'**
  String get timerReset;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Planlanan süre'**
  String get timerPlan;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı yok'**
  String get timerNoPlan;

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'{n} dakika'**
  String timerMinutes(int n);

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Kalan {time}'**
  String timerLeft(String time);

  /// Sunum (1.7)
  ///
  /// In tr, this message translates to:
  /// **'Süre {time} aşıldı'**
  String timerOver(String time);

  /// Sunum (1.7.1)
  ///
  /// In tr, this message translates to:
  /// **'İşaretçi: basılı tutup sürükleyin'**
  String get pointerPad;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraf yedeği'**
  String get sectionPhotoBackup;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Fotoğrafları bilgisayara kopyala'**
  String get overviewPhotoBackup;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Klasör seçin'**
  String get folderPickTitle;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Bu klasörü seç'**
  String get folderPickThis;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'İçinde klasör yok'**
  String get folderEmpty;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Değiştir'**
  String get change;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Yedeklemek için fotoğraflara izin verin. Telefondaki fotoğraflar değişmez ve silinmez.'**
  String get backupPermission;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'İzin ver'**
  String get backupAllow;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraflara izin verilmedi. Telefonun ayarlarından izin verebilirsiniz.'**
  String get backupNoAccess;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Fotoğraflar okunamadı'**
  String get backupReadFailed;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Hepsi yedeklendi'**
  String get backupAllDone;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'{n} dosya yedeklenmedi'**
  String backupMissing(int n);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda {n} fotoğraf var'**
  String backupTotal(int n);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki klasör: {path}'**
  String backupFolder(String path);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Yedeklenmeyenleri yedekle'**
  String get backupStartAll;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Seçilen {n} dosyayı yedekle'**
  String backupStartSelected(int n);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Durdur'**
  String get backupStop;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total} yedeklendi'**
  String backupRunning(int done, int total);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'{n} dosya yedeklendi'**
  String backupDone(int n);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'{done} dosya yedeklendi, {failed} dosya yedeklenemedi'**
  String backupPartly(int done, int failed);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Durduruldu, {n} dosya yedeklendi'**
  String backupCancelled(int n);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayara ulaşılamadı. {n} dosya yedeklendi, kalanı sonra yedeklenir.'**
  String backupNoConnection(int n);

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar eşleştirmeyi kaldırmış. Yeniden eşleştirin.'**
  String get backupUnpaired;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'Bu klasöre yazılamıyor. Başka bir klasör seçin.'**
  String get backupBadFolder;

  /// Fotoğraf yedeği (1.8)
  ///
  /// In tr, this message translates to:
  /// **'{name}, yedeklendi'**
  String photoBackedUp(String name);

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Ev ağında kendiliğinden yedekle'**
  String get autoBackupTitle;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Bu Wi-Fi\'dayken yeni fotoğraflar bilgisayara kopyalanır'**
  String get autoBackupSubtitle;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Diğer klasörler de'**
  String get autoBackupAllFolders;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Ekran görüntüleri ve indirilen fotoğraflar da yedeklenir'**
  String get autoBackupAllFoldersSubtitle;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Kendiliğinden yedek için bütün fotoğraflara izin verin'**
  String get autoBackupAccess;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Önce evinizdeki Wi-Fi’a bağlanın'**
  String get autoBackupWifi;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar bu ağda değil. Evdeyken açın.'**
  String get autoBackupAway;

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'Son yedek {when}: {n} dosya'**
  String autoBackupLast(String when, int n);

  /// Otomatik fotoğraf yedeği (1.8.1)
  ///
  /// In tr, this message translates to:
  /// **'{when} tarihindeki yedek bitmedi, kalanı sonra sürer'**
  String autoBackupUnfinished(String when);

  /// Fotoğraf yedeği (1.8.2)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda {n} fotoğraf ve video var'**
  String backupTotalVideos(int n);

  /// Fotoğraf yedeği (1.8.2)
  ///
  /// In tr, this message translates to:
  /// **'Videolar da yedeklensin'**
  String get backupVideos;

  /// Fotoğraf yedeği (1.8.2)
  ///
  /// In tr, this message translates to:
  /// **'Yarım kalan {n} dosyayı sürdür'**
  String backupResume(int n);

  /// Fotoğraf yedeği (1.8.2)
  ///
  /// In tr, this message translates to:
  /// **'Yedekleme geçmişi'**
  String get backupHistory;

  /// Fotoğraf yedeği (1.8.2)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayara henüz bir şey yedeklenmedi'**
  String get backupHistoryEmpty;

  /// Fotoğraf yedeği (1.8.2)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda yer kalmadı. Yer açın ya da başka bir klasör seçin.'**
  String get backupNoSpace;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'Telefona gelen uyarılar'**
  String get pcAlertsTitle;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'Disk dolunca'**
  String get pcAlertDisk;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'10 GB’tan ya da diskin %10’undan az yer kalınca'**
  String get pcAlertDiskSubtitle;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'Pil azalınca'**
  String get pcAlertBattery;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'Dizüstü şarjda değilken %20 ve %10’da'**
  String get pcAlertBatterySubtitle;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki uygulamayı güncelleyin'**
  String get pcAlertsOld;

  /// Bilgisayar uyarıları (1.9)
  ///
  /// In tr, this message translates to:
  /// **'Uyarıları görmek için telefonun ayarlarından bildirimlere izin verin'**
  String get pcAlertsNoPermission;

  /// Biten iş bildirimi (1.9.1)
  ///
  /// In tr, this message translates to:
  /// **'İzlenen işlem bitince'**
  String get pcAlertJob;

  /// Biten iş bildirimi (1.9.1)
  ///
  /// In tr, this message translates to:
  /// **'İşlemler\'de ziline dokunduğunuz işlem bitince'**
  String get pcAlertJobSubtitle;

  /// Biten iş bildirimi (1.9.1)
  ///
  /// In tr, this message translates to:
  /// **'Bitince haber ver'**
  String get processWatch;

  /// Biten iş bildirimi (1.9.1)
  ///
  /// In tr, this message translates to:
  /// **'Haber vermekten vazgeç'**
  String get processUnwatch;

  /// Biten iş bildirimi (1.9.1)
  ///
  /// In tr, this message translates to:
  /// **'{name} bitince bildirim gelecek'**
  String processWatched(String name);

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardan yanıt ve düğmeler'**
  String get allowReply;

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardan sizin adınıza mesaj yanıtlanabilir'**
  String get allowReplyHint;

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'{name} için yanıt'**
  String replyHint(String name);

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Yanıtı gönder'**
  String get replySend;

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Yanıt gönderildi: {name}'**
  String replySent(String name);

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda yapıldı: {name}'**
  String notificationActionDone(String name);

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Gönderilmedi, bildirim değişmiş ya da kapanmış'**
  String get notificationChanged;

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Bu düğme için telefonun kilidini açın'**
  String get notificationLocked;

  /// Bildirime yanıt (1.10)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda Ayarlar → Erişim’den bilgisayardan yanıt ve düğmeleri açın'**
  String get replyNotAllowed;

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'Hangi bilgisayara gitsin? İndirilenler klasörüne konur.'**
  String get sendFilesPick;

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'{count} dosya'**
  String sendFilesCount(int count);

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'Gönderilecek dosya yok.'**
  String get sendFilesNone;

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'{device} bilgisayarının İndirilenler klasörüne gönderildi'**
  String sendFilesDone(String device);

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'{done} dosya gönderildi, {failed} dosya gönderilemedi'**
  String sendFilesPartly(int done, int failed);

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'Gönderme durduruldu'**
  String get sendFilesCancelled;

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptu, dosya gönderilemedi'**
  String get sendFilesNoConnection;

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda İndirilenler klasörüne ulaşılamadı'**
  String get sendFilesNoFolder;

  /// Paylaş menüsünden dosya gönderme (1.11)
  ///
  /// In tr, this message translates to:
  /// **'Arka planda sürdür'**
  String get sendFilesBackground;

  /// Çoklu gönderimde ilerleme
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total} dosya'**
  String sendFilesProgress(int done, int total);

  /// Paylaş menüsünde listenin başındaki bilgisayar
  ///
  /// In tr, this message translates to:
  /// **'Son gönderilen'**
  String get sendFilesLast;

  /// Pano kutusunda görsel anahtarı (telefonda)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda kopyalanan görseller de bu telefona gelsin'**
  String get clipboardImagesToPhone;

  /// Pano kutusunda görsel anahtarı (bilgisayarda)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayarda kopyalanan görseller de gitsin'**
  String get clipboardImagesFromPc;

  /// Pano kutusunda son aktarım
  ///
  /// In tr, this message translates to:
  /// **'Son: {time} · Görsel çok büyük olduğu için gönderilmedi'**
  String clipboardLastImageTooLarge(String time);

  /// Pano kutusunda görsel anahtarı, iki yön
  ///
  /// In tr, this message translates to:
  /// **'Görselleri de eşitle'**
  String get clipboardImagesBoth;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Telefonumu bul'**
  String get findPhone;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Telefon sessizdeyken de yüksek sesle çalar'**
  String get findPhoneHint;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Telefon çalıyor. Kilidi açılınca ya da iki dakika sonra susar.'**
  String get findPhoneRinging;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Çaldır'**
  String get findPhoneStart;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Sustur'**
  String get findPhoneStop;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda bu özellik kapalı. Telefonda Ayarlar → Bu telefona erişim bölümünden açın.'**
  String get findPhoneOff;

  /// Telefonumu bul (1.13)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş bilgisayarlar telefonu sessizdeyken de çaldırabilir'**
  String get findPhoneAllowHint;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Otomasyonlar'**
  String get automations;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Yeni kural'**
  String get automationNew;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Ekle'**
  String get automationAdd;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Örneğin: telefon evden çıkınca bu bilgisayarı kilitle'**
  String get automationHint;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'{name} {minutes} dakikadır ağda yoksa'**
  String automationLeft(String name, int minutes);

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'{name} ağa geri gelince'**
  String automationArrived(String name);

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmesi kaldırılmış cihaz'**
  String get automationNoDevice;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz bu ağda henüz görülmedi. Bir kez bağlanınca kural çalışır.'**
  String get automationNotSeen;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı kilitle'**
  String get automationLock;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı uyut'**
  String get automationSleep;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Sesi kapat'**
  String get automationMute;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Sesi aç'**
  String get automationUnmute;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Kuralı sil'**
  String get automationRemove;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bu kural silinsin mi?'**
  String get automationRemoveConfirm;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Ne zaman'**
  String get automationWhen;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ağdan çıkınca'**
  String get automationWhenLeft;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ağa geri gelince'**
  String get automationWhenArrived;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz'**
  String get automationDevice;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Ne kadar süre yoksa'**
  String get automationWait;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'{count} dakika'**
  String automationMinutes(int count);

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Ne yapılsın'**
  String get automationDo;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Telefonun Wi-Fi\'si kapanırsa da ağdan çıkmış sayılır.'**
  String get automationNetworkNote;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'{days}, saat {time}'**
  String automationTime(String days, String time);

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Pil %{percent} düzeyine inince'**
  String automationBattery(int percent);

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Her gün'**
  String get automationEveryDay;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Hafta içi'**
  String get automationWeekdays;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı kapat'**
  String get automationShutdown;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Belli bir saatte'**
  String get automationWhenTime;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın pili azalınca'**
  String get automationWhenBattery;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Pil düzeyi'**
  String get automationLevel;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Saat: {time}'**
  String automationClock(String time);

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar uykudaysa kural çalışmaz. Kapatmadan iki dakika önce haber verilir, iptal edebilirsiniz.'**
  String get automationTimeNote;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar prizdeyken çalışmaz. Kapatmadan iki dakika önce haber verilir, iptal edebilirsiniz.'**
  String get automationBatteryNote;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Kural geçmişi'**
  String get automationHistory;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Henüz çalışan kural yok.'**
  String get automationHistoryEmpty;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Geçmiş okunamadı.'**
  String get automationHistoryError;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Yapılamadı: kullanıcı oturumu açık değildi'**
  String get automationNoSession;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Yapılamadı'**
  String get automationFailed;

  /// Mesaj bildirimleri (3.6)
  ///
  /// In tr, this message translates to:
  /// **'Mesaj gelince'**
  String get pcAlertMessage;

  /// Mesaj bildirimleri (3.6)
  ///
  /// In tr, this message translates to:
  /// **'Uygulama kapalıyken de bildirilir'**
  String get pcAlertMessageSubtitle;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Otomasyon çalışınca'**
  String get pcAlertRule;

  /// Otomasyonlar (1.14)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki kurallardan biri bir şey yapınca'**
  String get pcAlertRuleSubtitle;

  /// Bluetooth bağlantısında kapalı özellik
  ///
  /// In tr, this message translates to:
  /// **'Wi-Fi gerekir'**
  String get capNeedsNetwork;

  /// Bilgisayara Bluetooth'tan bağlı
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth ile bağlı'**
  String get presenceBluetoothConnected;

  /// Bilgisayar ayarı
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth\'tan bağlantı'**
  String get allowBluetooth;

  /// allowBluetooth açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Wi-Fi yokken telefon Bluetooth\'tan bağlanır. Ekran, dosyalar ve ses Wi-Fi ister.'**
  String get allowBluetoothHint;

  /// Bluetooth'tan ilk eşleşme açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth\'tan eşleşeceksiniz. Bilgisayarda Cihaz ekle\'yi açıp çıkan kodu yazın.'**
  String get btPairHint;

  /// Bluetooth'tan eşleşirken bağlanılamadı
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth\'tan ulaşılamadı. Bilgisayarda Uzaktan Kontrol\'ün güncel, Bluetooth\'un açık olduğuna bakın.'**
  String get btTunnelFailed;

  /// Bluetooth bağlantısında oyun kolu sayfası
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth\'tayken oyun kolu, telefonun Bluetooth kolu olarak çalışır.'**
  String get btPadOnly;

  /// transport_unsupported ve too_large hataları
  ///
  /// In tr, this message translates to:
  /// **'Bu, Bluetooth bağlantısında çalışmaz. Wi-Fi\'ye bağlanıp yeniden deneyin.'**
  String get errNeedsNetwork;

  /// Bağlantı seçimi düğmesi ve başlığı
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı yolu'**
  String get linkTitle;

  /// Otomatik
  ///
  /// In tr, this message translates to:
  /// **'Otomatik'**
  String get linkAuto;

  /// Önce Wi-Fi, ulaşılamazsa Bluetooth
  ///
  /// In tr, this message translates to:
  /// **'Önce Wi-Fi, ulaşılamazsa Bluetooth'**
  String get linkAutoHint;

  /// Wi-Fi / ağ
  ///
  /// In tr, this message translates to:
  /// **'Wi-Fi / ağ'**
  String get linkNetwork;

  /// Bütün özellikler çalışır
  ///
  /// In tr, this message translates to:
  /// **'Bütün özellikler çalışır'**
  String get linkNetworkHint;

  /// Bluetooth
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth'**
  String get linkBluetooth;

  /// Ekran, dosyalar ve bilgisayarın sesi kapalıdır
  ///
  /// In tr, this message translates to:
  /// **'Ekran, dosyalar ve bilgisayarın sesi kapalıdır'**
  String get linkBluetoothHint;

  /// Şu anki yol
  ///
  /// In tr, this message translates to:
  /// **'Kullanılıyor'**
  String get linkInUse;

  /// Seçim, cihazın bağlantısı kapanınca Otomatik'e döner.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kapanınca seçim Otomatik\'e döner.'**
  String get linkSessionOnly;

  /// Seçtiğiniz yola ulaşılamadı. Bağlantı yeniden Otomatik.
  ///
  /// In tr, this message translates to:
  /// **'Seçtiğiniz bağlantı kurulamadı, Otomatik\'e dönüldü.'**
  String get linkFellBack;

  /// Bu yoldan bağlanılamadı. Önceki bağlantı sürüyor.
  ///
  /// In tr, this message translates to:
  /// **'Bu bağlantı kurulamadı, önceki sürüyor.'**
  String get linkChooseFailed;

  /// Bluetooth'a geçince ekran yayını durur.
  ///
  /// In tr, this message translates to:
  /// **'Bluetooth\'a geçince ekran yayını durur.'**
  String get linkStopsStream;

  /// Yayını durdurup Bluetooth'a geçme onayı
  ///
  /// In tr, this message translates to:
  /// **'Geç'**
  String get linkSwitch;

  /// Yayın bağlandı, hiç kare gelmedi
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kuruldu ama görüntü gelmiyor. Bilgisayarın ekranını açıp yeniden deneyin.'**
  String get screenNoVideo;

  /// Ana ekran kısayolları (2.1)
  ///
  /// In tr, this message translates to:
  /// **'Ana ekran kısayolları'**
  String get homeControlsTitle;

  /// Ana ekran kısayolları (2.1)
  ///
  /// In tr, this message translates to:
  /// **'Kısayollar bu bilgisayarı yönetsin'**
  String get homeControlsUse;

  /// Ana ekran kısayolları (2.1)
  ///
  /// In tr, this message translates to:
  /// **'Ana ekrana ve hızlı ayarlara eklediğiniz düğmeler bu bilgisayarda çalışır'**
  String get homeControlsSubtitle;

  /// Çalan medya kartı
  ///
  /// In tr, this message translates to:
  /// **'Oynat'**
  String get mediaPlay;

  /// Çalan medya kartı
  ///
  /// In tr, this message translates to:
  /// **'Duraklat'**
  String get mediaPause;

  /// Oynatıcı parça adını bildirmiyor
  ///
  /// In tr, this message translates to:
  /// **'Adsız medya'**
  String get mediaUntitled;

  /// Windows uyarısı (ad gizliyken) ve şerit
  ///
  /// In tr, this message translates to:
  /// **'Gelen arama'**
  String get callTitle;

  /// Windows uyarısının başlığı
  ///
  /// In tr, this message translates to:
  /// **'Gelen arama: {caller}'**
  String callTitleFrom(String caller);

  /// Aramayı gösteren uygulama ve telefon
  ///
  /// In tr, this message translates to:
  /// **'{app} · {device}'**
  String callDetail(String app, String device);

  /// Telefon ad ya da numara göstermedi
  ///
  /// In tr, this message translates to:
  /// **'Bilinmeyen arayan'**
  String get callUnknown;

  /// Telefonun zilini susturan düğme
  ///
  /// In tr, this message translates to:
  /// **'Sustur'**
  String get callSilence;

  /// Sustur düğmesinin ekran okuyucu metni
  ///
  /// In tr, this message translates to:
  /// **'Telefonun zilini sustur: {caller}'**
  String callSilenceLabel(String caller);

  /// Zil susturuldu
  ///
  /// In tr, this message translates to:
  /// **'Zil susturuldu'**
  String get callSilenced;

  /// call.silence not_silenced
  ///
  /// In tr, this message translates to:
  /// **'Telefon zili susturmaya izin vermedi'**
  String get callSilenceFailed;

  /// Arama şeridini kapatır; telefon çalmayı sürdürür
  ///
  /// In tr, this message translates to:
  /// **'Gizle'**
  String get callHide;

  /// Bildirimler sayfasındaki anahtar
  ///
  /// In tr, this message translates to:
  /// **'Gelen aramaları bu PC\'de göster'**
  String get callShow;

  /// callShow açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Telefon çalınca arayan burada görünür, zili buradan susturabilirsiniz'**
  String get callShowHint;

  /// Telefon aramaları paylaşmıyor
  ///
  /// In tr, this message translates to:
  /// **'Önce telefonda Ayarlar → Bu telefona erişim → Gelen aramaları paylaş\'ı açın'**
  String get callShowNeedsPhone;

  /// Telefondaki anahtar (ADR-0060)
  ///
  /// In tr, this message translates to:
  /// **'Gelen aramaları paylaş'**
  String get callShare;

  /// callShare açıklaması
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş bilgisayarlar arayanın adını görür ve zili susturabilir'**
  String get callShareHint;

  /// Kamera
  ///
  /// In tr, this message translates to:
  /// **'Kamera'**
  String get sectionCamera;

  /// Telefonu bilgisayarın kamerası olarak kullanın
  ///
  /// In tr, this message translates to:
  /// **'Telefonu bilgisayarın kamerası olarak kullanın'**
  String get cameraOverview;

  /// Kamerayı telefonda başlatın
  ///
  /// In tr, this message translates to:
  /// **'Kamerayı telefonda başlatın'**
  String get cameraHowTitle;

  /// 1. Telefonda Uzaktan Kontrol'ü açın. 2. Ayarlar → Bu cihaz sayfasında Telefonu kamera yap'a dokunun. 3. Bu bilgisayarı seçip Kamerayı başlat'a dokunun.  Görüntü burada kendiliğinden açılır.
  ///
  /// In tr, this message translates to:
  /// **'1. Telefonda Uzaktan Kontrol\'ü açın.\n2. Ayarlar → Bu cihaz sayfasında Telefonu kamera yap\'a dokunun.\n3. Bu bilgisayarı seçip Kamerayı başlat\'a dokunun.'**
  String get cameraHowSteps;

  /// Kamerayı yalnız telefondan başlatabilirsiniz; bilgisayar açamaz.
  ///
  /// In tr, this message translates to:
  /// **'Kamerayı yalnız telefondan başlatabilirsiniz.'**
  String get cameraPrivacy;

  /// Telefonun kamerası hazır
  ///
  /// In tr, this message translates to:
  /// **'Telefonun kamerası hazır'**
  String get cameraReadyTitle;

  /// Görüntüyü aç
  ///
  /// In tr, this message translates to:
  /// **'Görüntüyü aç'**
  String get cameraShow;

  /// Telefonun kamera görüntüsü
  ///
  /// In tr, this message translates to:
  /// **'Telefonun kamera görüntüsü'**
  String get cameraPreview;

  /// Kamera görüntüsü bekleniyor…
  ///
  /// In tr, this message translates to:
  /// **'Kamera görüntüsü bekleniyor…'**
  String get cameraConnecting;

  /// Kamera açık
  ///
  /// In tr, this message translates to:
  /// **'Kamera açık'**
  String get cameraLive;

  /// Bağlantı kuruldu ama görüntü gelmiyor. Kamerayı telefondan kapatıp yeniden başlatın.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı kuruldu ama görüntü gelmiyor. Kamerayı telefondan kapatıp yeniden başlatın.'**
  String get cameraNoVideo;

  /// Kamera açık · {fps} kare/sn · {ms} ms
  ///
  /// In tr, this message translates to:
  /// **'Kamera açık · {fps} kare/sn · {ms} ms'**
  String cameraStats(int fps, int ms);

  /// Kamera
  ///
  /// In tr, this message translates to:
  /// **'Kamera'**
  String get cameraFacing;

  /// Ön
  ///
  /// In tr, this message translates to:
  /// **'Ön'**
  String get cameraFront;

  /// Arka
  ///
  /// In tr, this message translates to:
  /// **'Arka'**
  String get cameraBack;

  /// Çözünürlük
  ///
  /// In tr, this message translates to:
  /// **'Çözünürlük'**
  String get cameraResolution;

  /// Görüntüyü döndür
  ///
  /// In tr, this message translates to:
  /// **'Görüntüyü döndür'**
  String get cameraRotation;

  /// Döndür
  ///
  /// In tr, this message translates to:
  /// **'Döndür'**
  String get cameraRotate;

  /// Kamerayı kapat
  ///
  /// In tr, this message translates to:
  /// **'Kamerayı kapat'**
  String get cameraClose;

  /// Yeniden açmak için telefonda başlatmanız gerekir.
  ///
  /// In tr, this message translates to:
  /// **'Yeniden açmak için telefonda başlatmanız gerekir.'**
  String get cameraCloseHint;

  /// Kamera 5 dakika kullanılmadığı için kapandı.
  ///
  /// In tr, this message translates to:
  /// **'Kamera 5 dakika kullanılmadığı için kapandı.'**
  String get cameraEndTimeout;

  /// Kamera başka bir uygulamada kullanıldığı için kapandı.
  ///
  /// In tr, this message translates to:
  /// **'Kamera başka bir uygulamada kullanıldığı için kapandı.'**
  String get cameraEndInUse;

  /// Telefonda kamera izni verilmemiş.
  ///
  /// In tr, this message translates to:
  /// **'Telefonda kamera izni verilmemiş.'**
  String get cameraEndPermission;

  /// Bağlantı koptuğu için kamera kapandı.
  ///
  /// In tr, this message translates to:
  /// **'Bağlantı koptuğu için kamera kapandı.'**
  String get cameraEndConnection;

  /// Kamera bir sorun yüzünden kapandı. Yeniden başlatmayı deneyin.
  ///
  /// In tr, this message translates to:
  /// **'Kamera kapandı. Yeniden başlatın.'**
  String get cameraEndError;

  /// Telefonu kamera yap
  ///
  /// In tr, this message translates to:
  /// **'Telefonu kamera yap'**
  String get cameraPhoneTitle;

  /// Görüntü seçtiğiniz bilgisayarda açılır; ses gönderilmez
  ///
  /// In tr, this message translates to:
  /// **'Görüntü seçtiğiniz bilgisayarda açılır, ses gitmez'**
  String get cameraPhoneHint;

  /// Görecek bilgisayar
  ///
  /// In tr, this message translates to:
  /// **'Görecek bilgisayar'**
  String get cameraTarget;

  /// Eşleşmiş bilgisayar yok. Önce Ayarlar → Bu cihaz sayfasından bir bilgisayar eşleştirin.
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş bilgisayar yok. Önce bir bilgisayar eşleştirin.'**
  String get cameraNoPc;

  /// Önce Erişim ayarlarından bu telefonu uzaktan kontrole açın.
  ///
  /// In tr, this message translates to:
  /// **'Önce Erişim ayarlarından bu telefonu uzaktan kontrole açın.'**
  String get cameraAgentOff;

  /// Bu telefonda kullanılabilir kamera yok.
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonda kullanılabilir kamera yok.'**
  String get cameraUnsupported;

  /// Kamerayı başlat
  ///
  /// In tr, this message translates to:
  /// **'Kamerayı başlat'**
  String get cameraStart;

  /// Kamerayı durdur
  ///
  /// In tr, this message translates to:
  /// **'Kamerayı durdur'**
  String get cameraStop;

  /// {name} bekleniyor. Bilgisayarda bu telefonun Kamera sayfasını açın.
  ///
  /// In tr, this message translates to:
  /// **'{name} bekleniyor. Bilgisayarda bu telefonun Kamera sayfasını açın.'**
  String cameraWaiting(String name);

  /// {name} kamerayı görüyor
  ///
  /// In tr, this message translates to:
  /// **'{name} kamerayı görüyor'**
  String cameraSeen(String name);

  /// Kamera izni olmadan başlatılamaz. İzni uygulama ayarlarından verebilirsiniz.
  ///
  /// In tr, this message translates to:
  /// **'Kamera izni verilmedi. Telefonun ayarlarından izin verebilirsiniz.'**
  String get cameraNeedsPermission;

  /// Ayarları aç
  ///
  /// In tr, this message translates to:
  /// **'Ayarları aç'**
  String get cameraOpenSettings;

  /// Kamera başlatılamadı. Uygulamayı yeniden açıp deneyin.
  ///
  /// In tr, this message translates to:
  /// **'Kamera başlatılamadı. Uygulamayı yeniden açıp deneyin.'**
  String get cameraStartFailed;

  /// Uzun kullanımda telefon ısınır ve pili hızlı biter; şarjda tutun.
  ///
  /// In tr, this message translates to:
  /// **'Telefon ısınır ve pili hızlı biter, şarja takın.'**
  String get cameraPowerHint;

  /// Bütün uygulamalarda kullan
  ///
  /// In tr, this message translates to:
  /// **'Bütün uygulamalarda kullan'**
  String get cameraEverywhere;

  /// Kamera açıkken Zoom, Teams ve tarayıcıda Remote Control Kamera adıyla görünür
  ///
  /// In tr, this message translates to:
  /// **'Zoom ve Teams\'te Remote Control Kamera adıyla çıkar'**
  String get cameraEverywhereHint;

  /// Görüşme uygulamasında Remote Control Kamera'yı seçin
  ///
  /// In tr, this message translates to:
  /// **'Görüşme uygulamasında Remote Control Kamera\'yı seçin'**
  String get cameraEverywhereOn;

  /// Windows 11 gerekir. Görüntü bu uygulamada açılır.
  ///
  /// In tr, this message translates to:
  /// **'Bunun için Windows 11 gerekir.'**
  String get cameraEverywhereWindows11;

  /// Bu özellik kurulum programıyla gelir. Remote Control'ü kurulum paketinden yeniden kurun.
  ///
  /// In tr, this message translates to:
  /// **'Bu özellik kurulu değil. Remote Control\'ü kurulum dosyasından yeniden kurun.'**
  String get cameraEverywhereNotInstalled;

  /// Windows izin vermedi. Ayarlar > Gizlilik ve güvenlik > Kamera'da masaüstü uygulamalarına izin verip anahtarı yeniden açın.
  ///
  /// In tr, this message translates to:
  /// **'Windows izin vermedi. Ayarlar → Gizlilik ve güvenlik → Kamera\'da masaüstü uygulamalarına izin verin.'**
  String get cameraEverywhereDenied;

  /// Kamera öteki uygulamalara açılamadı. Anahtarı kapatıp yeniden açın.
  ///
  /// In tr, this message translates to:
  /// **'Kamera öteki uygulamalara açılamadı. Anahtarı kapatıp yeniden açın.'**
  String get cameraEverywhereFailed;

  /// Yönetici onayı penceresinin başlığı
  ///
  /// In tr, this message translates to:
  /// **'Yeni cihaz eklemek için onay gerekiyor'**
  String get pairingNeedsApproval;

  /// Süre sınırı olan bilgisayarda onay penceresinin başlığı
  ///
  /// In tr, this message translates to:
  /// **'Yönetici onayı gerekiyor'**
  String get elevationNeeded;

  /// Onay neden isteniyor: sınır başka hesapta
  ///
  /// In tr, this message translates to:
  /// **'{user} hesabında sınır yok, ama {names} hesabında süre sınırı var.'**
  String elevationLimitOther(String user, String names);

  /// Onay neden isteniyor; ekranda oturum yok
  ///
  /// In tr, this message translates to:
  /// **'{names} hesabında süre sınırı var.'**
  String elevationLimitOf(String names);

  /// Onay neden isteniyor: sınır açık hesapta
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda açık olan {user} hesabında süre sınırı var.'**
  String elevationLimitSelf(String user);

  /// elevationLimit… cümlesinden sonra gelir
  ///
  /// In tr, this message translates to:
  /// **'Bir Windows yönetici hesabıyla onaylanır. Parola saklanmaz.'**
  String get elevationByAdmin;

  /// elevationLimit… cümlesinden sonra gelir
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolasıyla onaylanır. Parola saklanmaz.'**
  String get elevationByParent;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bir hesapta süre sınırı var. Bir Windows yönetici hesabının adını ve parolasını girin.'**
  String get elevationAccountRequired;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu hesapla açılmaz. Süre sınırı olmayan bir Windows yönetici hesabı kullanın.'**
  String get elevationNotAdmin;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı olduğu için bir Windows yönetici hesabının adını ve parolasını girin. Parola saklanmaz.'**
  String get elevationAccountBody;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Yönetici hesabının adı'**
  String get elevationAccountLabel;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Yönettiğiniz cihaz'**
  String get managedDevice;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Kişi'**
  String get managedPerson;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Şu an kullandığınız cihaz'**
  String get managedHere;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Değişiklikler hemen uygulanır'**
  String get managedNow;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Hangi cihazı yöneteceksiniz?'**
  String get managedChoose;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Değişiklikler yalnız seçtiğiniz cihazda geçer.'**
  String get managedChooseHint;

  /// Güvenlik ağı cihaz çubuğu (6.5.3)
  ///
  /// In tr, this message translates to:
  /// **'Kuralları siz yönetiyorsunuz'**
  String get managedGuardYou;

  /// Güvenlik ağı cihaz çubuğu (6.5.3)
  ///
  /// In tr, this message translates to:
  /// **'Yetkin yok'**
  String get managedGuardNo;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefon'**
  String get managedThisPhone;

  /// Dijital denge cihaz çubuğu (6.5.2)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonun süresini eşli bir cihazdan koyabilirsiniz'**
  String get managedPhoneNo;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Dijital denge'**
  String get sectionBalance;

  /// Dijital denge eklentisi (6.5.1)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayarda kurulu değil'**
  String get balanceAbsent;

  /// Dijital denge eklentisi (6.5.1); düğmenin adı Kur
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda Uzaktan Kontrol\'ü açıp Dijital denge sayfasında Kur\'a basın.'**
  String get balanceAbsentHow;

  /// Dijital denge eklentisi (6.5.1)
  ///
  /// In tr, this message translates to:
  /// **'Önceki sınırlar şu an çalışmıyor, kurunca geri gelir.'**
  String get balanceAbsentLimits;

  /// No description provided for @balanceNotRunning.
  ///
  /// In tr, this message translates to:
  /// **'Çalışmıyor, sınırlar uygulanmıyor'**
  String get balanceNotRunning;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda geçen süre ve günlük sınır'**
  String get overviewBalance;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayarda dijital denge kullanılamıyor.'**
  String get balanceUnsupported;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'{m} dk'**
  String balanceMinutes(int m);

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'{h} sa'**
  String balanceHours(int h);

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'{h} sa {m} dk'**
  String balanceHoursMinutes(int h, int m);

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Günlük sınır kaydedildi'**
  String get auditBalanceSave;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Günlük sınır kaldırıldı'**
  String get auditBalanceRemove;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bugün uygulama'**
  String get auditBalanceSkip;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Sayılan gün düzeltildi'**
  String get auditBalanceAlign;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Günlük süre doldu'**
  String get auditBalanceReached;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın saati değişti'**
  String get auditBalanceClock;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Yönetici hesabı gerekli'**
  String get auditWhyAccount;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Hesap uygun değil'**
  String get auditWhyNotAdmin;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı kondu'**
  String get auditWhyLimited;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Windows yönetici hesabı'**
  String get auditByAccount;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarın saati değişince'**
  String get pcAlertClock;

  /// Dijital denge (5.0)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı varken saat beklenmedik biçimde ileri ya da geri alınırsa'**
  String get pcAlertClockSubtitle;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Ek süre istendi'**
  String get balanceAskSent;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Yanıt gelince bu bilgisayarda yazacak.'**
  String get balanceAskSentHint;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Ek süre istenemedi'**
  String get balanceAskFailed;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Ek süre istenince'**
  String get pcAlertAsk;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı olan kişi bilgisayardan ek süre isterse'**
  String get pcAlertAskSubtitle;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Ek süre istendi'**
  String get auditBalanceAsk;

  /// Ek süre (5.3)
  ///
  /// In tr, this message translates to:
  /// **'Ek süre isteği yanıtlandı'**
  String get auditBalanceAnswer;

  /// Kullanım saatleri ve istisnalar (5.4)
  ///
  /// In tr, this message translates to:
  /// **'Kullanım saatleri değiştirildi'**
  String get auditBalanceHours;

  /// Kullanım saatleri ve istisnalar (5.4)
  ///
  /// In tr, this message translates to:
  /// **'Sınıra sayılmayan uygulama değiştirildi'**
  String get auditBalanceExempt;

  /// Yönetici olarak bağlan seçilemiyor: PC'de izin kapalı
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda izin kapalı, \"ekran izleniyor\" yazısı görünmeye devam eder. İzni bilgisayarda Ayarlar → Bu PC\'ye erişim bölümünden verin.'**
  String get screenAdminConnectOff;

  /// indicator_not_allowed sonrası normal yayın
  ///
  /// In tr, this message translates to:
  /// **'Göstergeyle başlat'**
  String get screenStartWithIndicator;

  /// Cihaz sayfası: Yönetici Modu açıkken görünen simge
  ///
  /// In tr, this message translates to:
  /// **'Yönetici Modu açık'**
  String get adminModeIsOn;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı olduğu için ebeveyn parolasını girin. Parola saklanmaz.'**
  String get elevationParentBody;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolası'**
  String get elevationParentLabel;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Windows hesabıyla aç'**
  String get elevationUseAccount;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolasıyla aç'**
  String get elevationUseParent;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bu Windows hesabının parolası yok. Windows\'ta bir parola koyun ya da ebeveyn parolasını kullanın.'**
  String get elevationBlank;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolası sıfırlanınca'**
  String get pcAlertParent;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Kararan ekran kapatılırsa da haber verilir'**
  String get pcAlertParentSubtitle;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ortak hesap ayarı değiştirildi'**
  String get auditBalanceShare;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolası ayarı'**
  String get auditBalancePassword;

  /// Karartılmış ekrandan parolayla kapatma ya da hesap değiştirme (7.10.0)
  ///
  /// In tr, this message translates to:
  /// **'Ekran kararmışken şifreyle kapatıldı'**
  String get auditBalancePower;

  /// Kapatma şifresi açıldı ya da kapatıldı (7.10.0)
  ///
  /// In tr, this message translates to:
  /// **'Kapatmadan önce şifre sorma ayarı'**
  String get auditBalanceShutdownLock;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Kararan ekranda parola girildi'**
  String get auditBalanceUnlock;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Kararan ekran kapatıldı'**
  String get auditBalanceShadeClosed;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ebeveyn parolası'**
  String get auditByParent;

  /// Ortak hesap ve ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Windows hesabının parolası yok'**
  String get auditWhyBlank;

  /// Ebeveyn parolası (5.6.1)
  ///
  /// In tr, this message translates to:
  /// **'Önce bir telefon eşleştirin. Yoksa unuttuğunuz parolayı sıfırlayamazsınız.'**
  String get balanceParentNoPhone;

  /// Şimdi çocuk kullanıyor (5.6.2)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarı verdiniz'**
  String get balanceChildStarted;

  /// Şimdi çocuk kullanıyor (5.6.2)
  ///
  /// In tr, this message translates to:
  /// **'Süre işlemeye başladı. Geri almak parola ister'**
  String get balanceChildStartedHint;

  /// Şimdi çocuk kullanıyor (5.6.2)
  ///
  /// In tr, this message translates to:
  /// **'Verilemedi'**
  String get balanceChildFailed;

  /// Şimdi çocuk kullanıyor (5.6.2)
  ///
  /// In tr, this message translates to:
  /// **'Sürenin kime işlediğini değiştirme'**
  String get auditBalanceChildOnly;

  /// Şimdi çocuk kullanıyor (5.6.2)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar birine verildi'**
  String get auditBalanceChildOn;

  /// Şimdi çocuk kullanıyor (5.6.2)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar geri alındı'**
  String get auditBalanceChildOff;

  /// Günlere göre süre ve tatiller (5.6.3)
  ///
  /// In tr, this message translates to:
  /// **'Tatilleri değiştirme'**
  String get auditBalanceHolidays;

  /// Çocuk profilleri (5.6.4)
  ///
  /// In tr, this message translates to:
  /// **'Kişi kaydedildi'**
  String get auditBalanceKidSave;

  /// Çocuk profilleri (5.6.4)
  ///
  /// In tr, this message translates to:
  /// **'Kişi silindi'**
  String get auditBalanceKidRemove;

  /// Çocuk profilleri (5.6.4)
  ///
  /// In tr, this message translates to:
  /// **'Hesabı kullanan kişi değişti'**
  String get auditBalanceProfile;

  /// Koruma rehberi (5.6.6)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı hizmeti kapalıydı'**
  String get auditBalanceOff;

  /// Koruma rehberi (5.6.6)
  ///
  /// In tr, this message translates to:
  /// **'Sınırsız yeni hesap'**
  String get auditBalanceNewAccount;

  /// Telefondan hızlı işlemler (5.6.7)
  ///
  /// In tr, this message translates to:
  /// **'Telefondan hızlı işlem'**
  String get auditBalanceQuick;

  /// Telefondan hızlı işlemler (5.6.7)
  ///
  /// In tr, this message translates to:
  /// **'Hızlı işlem onayı değişti'**
  String get auditBalanceQuickKey;

  /// İzinli ve engelli uygulamalar (5.6.8)
  ///
  /// In tr, this message translates to:
  /// **'İzinli ve engelli uygulamalar değişti'**
  String get auditBalanceGate;

  /// Yeni uygulama onayı (5.6.9)
  ///
  /// In tr, this message translates to:
  /// **'Uygulama izni isteği yanıtlandı'**
  String get auditBalanceAppAnswer;

  /// Uygulama kategorileri (5.6.10)
  ///
  /// In tr, this message translates to:
  /// **'Uygulamanın kategorisi değiştirildi'**
  String get auditBalanceCategory;

  /// Ödev saati (5.6.11)
  ///
  /// In tr, this message translates to:
  /// **'Ödev saati değiştirildi'**
  String get auditBalanceHomework;

  /// Mola (5.6.13)
  ///
  /// In tr, this message translates to:
  /// **'Mola ayarı değiştirildi'**
  String get auditBalanceBreaks;

  /// Görevler (5.6.14)
  ///
  /// In tr, this message translates to:
  /// **'Görev kaydedildi'**
  String get auditBalanceTaskSave;

  /// Görevler (5.6.14)
  ///
  /// In tr, this message translates to:
  /// **'Görev silindi'**
  String get auditBalanceTaskRemove;

  /// Görevler (5.6.14)
  ///
  /// In tr, this message translates to:
  /// **'Görev yanıtlandı'**
  String get auditBalanceTaskAnswer;

  /// Birden çok bilgisayar (5.6.15)
  ///
  /// In tr, this message translates to:
  /// **'Bütün bilgisayarlarda bugün'**
  String get allBalanceTitle;

  /// Birden çok bilgisayar (5.6.15)
  ///
  /// In tr, this message translates to:
  /// **'Bağlanılıyor…'**
  String get allBalanceLoading;

  /// Güvenlik ağı (5.7)
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik ağı'**
  String get sectionNetworkGuard;

  /// Güvenlik ağı (5.7)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda kapalı siteler'**
  String get overviewNetworkGuard;

  /// Güvenlik ağı (5.7)
  ///
  /// In tr, this message translates to:
  /// **'Kuralları hangi cihazın göndereceğini seçin'**
  String get networkGuardLocal;

  /// Güvenlik ağı (5.7.4)
  ///
  /// In tr, this message translates to:
  /// **'Kurulu değil'**
  String get networkGuardInstall;

  /// Güvenlik ağı (5.7.4)
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürüm var'**
  String get networkGuardUpdate;

  /// Güvenlik ağı (5.7)
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik ağı durursa bildirim gelsin mi?'**
  String get networkGuardAlertOffer;

  /// Güvenlik ağı (5.7)
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik ağı durunca'**
  String get pcAlertGuard;

  /// Güvenlik ağı (5.7)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefon yöneticiyse haber verilir'**
  String get pcAlertGuardSubtitle;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Seçtiğiniz siteleri kapatır'**
  String get guardHubHint;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Seçtiğiniz siteleri bu cihazda ya da eşli cihazlarda kapatır. Eklentiyi siteleri kapatacağınız cihaza kurun.'**
  String get guardHubIntro;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Denetlenebilecek cihazlar'**
  String get guardHubDevices;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Ulaşılamadı, yeniden denemek için dokunun'**
  String get guardHubNoReach;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Kurulu değil'**
  String get guardHubAbsent;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Kurulu, yönetici seçilmemiş'**
  String get guardHubNoManager;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Kuralları başka bir cihaz yönetiyor'**
  String get guardHubOther;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Kuralları bu cihaz yönetiyor'**
  String get guardHubManaged;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Kurallar uygulanamıyor'**
  String get guardHubProblem;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Çalışmıyor, bütün siteler açık'**
  String get guardHubStopped;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'{device} cihazında Uzaktan Kontrol\'ü açıp Güvenlik ağı sayfasından kurun.'**
  String guardHubHow(String device);

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaza kur'**
  String get guardHubInstall;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda kurulu'**
  String get guardHubInstalled;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik ağını bu cihazdan kaldır'**
  String get guardRemove;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Uzaktan Kontrol kurulu kalır'**
  String get guardRemoveHint;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik ağı kaldırılsın mı?'**
  String get guardRemoveTitle;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazdaki kurallar silinir ve bütün siteler açılır. Yönetici telefonuna haber gider.'**
  String get guardRemoveBody;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Kaldır'**
  String get guardRemoveYes;

  /// Güvenlik ağı sayfası (5.8.0)
  ///
  /// In tr, this message translates to:
  /// **'Güvenlik ağı kaldırılamadı'**
  String get guardRemoveFailed;

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Yanıtla'**
  String get callAnswer;

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Aramayı telefonda yanıtla: {caller}'**
  String callAnswerLabel(String caller);

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Reddet'**
  String get callDecline;

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Aramayı reddet: {caller}'**
  String callDeclineLabel(String caller);

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Telefon bunu yapamadı, telefondan deneyin'**
  String get callActionFailed;

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardan yanıtlama'**
  String get callActionsAllow;

  /// Aramayı bilgisayardan yönetme (5.10.0, ADR-0091)
  ///
  /// In tr, this message translates to:
  /// **'Eşleşmiş bilgisayarlar aramayı açabilir ya da reddedebilir. Konuşma telefonda sürer.'**
  String get callActionsAllowHint;

  /// Arka planda Bluetooth klavye (5.11.0, ADR-0092)
  ///
  /// In tr, this message translates to:
  /// **'Arka planda bağlı kal'**
  String get btBackground;

  /// Arka planda Bluetooth klavye (5.11.0, ADR-0092)
  ///
  /// In tr, this message translates to:
  /// **'Başka uygulamaya geçince ya da ekran kapanınca bağlantı sürer'**
  String get btBackgroundHint;

  /// Ayarlar → Görünüm
  ///
  /// In tr, this message translates to:
  /// **'Dil'**
  String get lookLanguage;

  /// Ayarlar → Görünüm
  ///
  /// In tr, this message translates to:
  /// **'Boşluk'**
  String get comboSpace;

  /// Ayarlar → Görünüm
  ///
  /// In tr, this message translates to:
  /// **'Parmak izi kullanılamıyor'**
  String get quickApproveUnavailable;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'Masaüstü'**
  String get rootDesktop;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'Belgeler'**
  String get rootDocuments;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'İndirilenler'**
  String get rootDownloads;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'Resimler'**
  String get rootPictures;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'Dahili depolama'**
  String get rootInternal;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'SD kart'**
  String get rootSdCard;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'Yerel Disk'**
  String get rootLocalDisk;

  /// Dosya kökleri: ajanın Türkçe adının karşılığı
  ///
  /// In tr, this message translates to:
  /// **'Çıkarılabilir Disk'**
  String get rootRemovable;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Güncelleme'**
  String get updateGroup;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürümleri denetle'**
  String get updateAuto;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Günde bir kez yeni sürüme bakar. Hiçbir bilginiz gönderilmez.'**
  String get updateAutoHint;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Şimdi denetle'**
  String get updateCheckNow;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Denetleniyor…'**
  String get updateChecking;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Uygulama güncel.'**
  String get updateNone;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Henüz yayımlanmış bir sürüm yok.'**
  String get updateNoRelease;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürüm hazır: {version}'**
  String updateNew(String version);

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Kur'**
  String get updateInstall;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Yeniden dene'**
  String get updateRetry;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Sonra'**
  String get updateLater;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Yenilikler'**
  String get updateNotes;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Kurulurken uygulama kapanır, bitince kendisi açılır.'**
  String get updateHintPc;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'İndirilince Android kurmak için onayınızı ister.'**
  String get updateHintPhone;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'İndiriliyor: %{percent}'**
  String updateDownloading(int percent);

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Hazırlanıyor…'**
  String get updatePreparing;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Kurulum başladı. Uygulama kapanır, bitince kendisi açılır.'**
  String get updateStarted;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Android\'in kurma onayı bekleniyor.'**
  String get updateWaiting;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Açılan ayarda bu uygulamaya yükleme izni verin, sonra yeniden deneyin.'**
  String get updatePermission;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Onay verilmedi, güncelleme kurulmadı.'**
  String get updateCancelled;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Yeni sürüme bakılamadı. İnternet bağlantınıza bakın.'**
  String get updateOffline;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'İndirilen dosya güvenlik kontrolünden geçmedi, kurulmadı.'**
  String get updateUntrusted;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Başka bir güncelleme sürüyor.'**
  String get updateBusy;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Güncelleme tamamlanamadı.'**
  String get updateFailed;

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'{version} sürümü kurulamadı, önceki sürüm çalışıyor.'**
  String updateLastFailed(String version);

  /// Uygulama güncellemesi (ADR-0094)
  ///
  /// In tr, this message translates to:
  /// **'Bu kopya kendini güncelleyemez. Yeni sürümü elle kurun.'**
  String get updateUnsupported;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Klasör eşitleme'**
  String get sectionFolderSync;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bir klasör iki cihazda hep aynı kalsın'**
  String get overviewFolderSync;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'İki klasör hep aynı kalır. Birinde sildiğiniz dosya ötekinden de silinir, 30 gün Silinenler klasöründe durur.'**
  String get syncIntro;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Klasör ekle'**
  String get syncAdd;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Önce telefondaki klasörü seçin'**
  String get syncPickPhone;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Klasörleri okuyup yazmak için “Tüm dosyalara erişim” izni gerekir'**
  String get syncAccess;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bu klasör eşitlenemez. Telefonun deposundan bir klasör seçin.'**
  String get syncUnsupported;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bütün depolama eşitlenemez. İçinden bir klasör seçin.'**
  String get syncWhole;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bu klasör zaten eşitlenen bir klasörle iç içe'**
  String get syncOverlap;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Telefon: {path}'**
  String syncPhoneSide(String path);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayar: {path}'**
  String syncPcSide(String path);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Şimdi eşitle'**
  String get syncNow;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Ev ağında kendiliğinden eşitle'**
  String get syncAuto;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Değişiklikler birkaç dakika içinde geçer, uygulama kapalıyken 15 dakikayı bulabilir'**
  String get syncAutoHint;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Henüz eşitlenmedi'**
  String get syncNever;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Klasörler karşılaştırılıyor…'**
  String get syncChecking;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{done} / {total} · {name}'**
  String syncRunning(int done, int total, String name);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{when}: değişiklik yok'**
  String syncSame(String when);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{when}: {sent} gönderildi, {received} alındı, {trashed} çöpe taşındı'**
  String syncResult(String when, int sent, int received, int trashed);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{n} dosya iki yanda da değişmişti, iki hâli de duruyor'**
  String syncConflicts(int n);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{n} dosya eşitlenemedi, sonra yeniden denenir'**
  String syncFailed(int n);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{n} dosyanın adında Windows\'un kabul etmediği karakter var. Telefonda adlarını değiştirin.'**
  String syncSkipped(int n);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'{n} dosya silinmiş görünüyor. Yanlışlık olabilir diye eşitleme durdu.'**
  String syncAsk(int n);

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Karşıda da çöpe taşı'**
  String get syncAskDelete;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Geri kopyala'**
  String get syncAskRestore;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Eşitlemeyi kaldır'**
  String get syncRemove;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bu klasörün eşitlemesi kaldırılsın mı?'**
  String get syncRemoveTitle;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Dosyalar iki cihazda da olduğu gibi kalır.'**
  String get syncRemoveBody;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayardaki klasör bulunamadı, hiçbir şey değişmedi'**
  String get syncErrorFolder;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Telefondaki klasör bulunamadı, hiçbir şey değişmedi'**
  String get syncErrorLocal;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda yer kalmadı'**
  String get syncErrorPhoneSpace;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Klasörde 50.000\'den fazla dosya var'**
  String get syncErrorTooMany;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayara ulaşılamadı, kalanı sonra eşitlenir'**
  String get syncErrorConnection;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Eşitleme tamamlanamadı'**
  String get syncErrorOther;

  /// Klasör eşitleme (6.1)
  ///
  /// In tr, this message translates to:
  /// **'Durduruldu, kalanı sonra eşitlenir'**
  String get syncCancelled;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Ekranı kaydet'**
  String get screenRecordStart;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Kaydı durdur ve kaydet'**
  String get screenRecordStop;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Ekran kaydı {name} {date}'**
  String screenRecordFile(String name, String date);

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Kayıt başladı, ses kaydedilmez. Karşı cihazda kaydedildiği yazar.'**
  String get screenRecordStarted;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Kayıt kaydedildi: {path}'**
  String screenRecordSaved(String path);

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Kayıt {count} dosya olarak kaydedildi: {path}'**
  String screenRecordSavedMany(int count, String path);

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Kaydedilecek görüntü gelmedi'**
  String get screenRecordEmpty;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Kayıt kaydedilemedi'**
  String get screenRecordFailed;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Karşı cihaz \"kaydediliyor\" yazısını gösteremediği için kayıt başlamadı. Bilgisayarda oturumun, telefonda bildirimlerin açık olduğuna bakın.'**
  String get screenRecordNoIndicator;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazın ekranı kaydedilemiyor'**
  String get screenRecordUnsupported;

  /// Ekran kaydı (ADR-0096)
  ///
  /// In tr, this message translates to:
  /// **'Ekran kaydı'**
  String get auditScreenRecord;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir erişimi'**
  String get guestAccess;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Birine bir süreliğine ekranınızı gösterin'**
  String get guestAccessHint;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir kodu'**
  String get guestCreate;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir ne kadar izlesin?'**
  String get guestPickTitle;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir yalnız ekranınızı görür, hiçbir şeye dokunamaz.'**
  String get guestPickBody;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir {time} boyunca yalnız ekranınızı görür.'**
  String guestOffer(String time);

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir · {time} kaldı'**
  String guestLeft(String time);

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir'**
  String get guestMark;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihazda misafirsiniz, yalnız ekranını görürsünüz. Süre dolunca bağlantı kapanır.'**
  String get guestHere;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir süreniz bitti. Yeniden görmek için cihazın sahibinden yeni bir kod isteyin.'**
  String get guestEnded;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'{clientName} misafir olarak ekranınızı görmek istiyor. Kodlar aynıysa onaylayın, değilse reddedin.'**
  String guestSasBody(String clientName);

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Sıkı mod açıkken misafir alınamaz. Önce sıkı modu kapatın.'**
  String get errGuestStrict;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir yalnız ekranı izleyebilir.'**
  String get errGuestOnly;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Bu cihaz zaten eşleşmiş, misafir koduna gerek yok.'**
  String get errAlreadyPaired;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir süresi doldu'**
  String get screenStopGuest;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Yalnız izleme'**
  String get screenViewOnly;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Misafir bağlandı'**
  String get auditGuest;

  /// Misafir erişimi (6.3)
  ///
  /// In tr, this message translates to:
  /// **'Davet et'**
  String get guestInvite;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Sesli komut'**
  String get voiceTitle;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Dinliyorum…'**
  String get voiceListening;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Dinleme durdu'**
  String get voiceStopped;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Yapılıyor…'**
  String get voiceRunning;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Tamam'**
  String get voiceDone;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Hangi cihazda?'**
  String get voiceWhich;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'{device}: {action}. Kaydedilmemiş işler kaybolabilir.'**
  String voiceConfirm(String action, String device);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'\"Bilgisayarı kilitle\", \"Sesi yüzde 30 yap\", \"Spotify\'ı aç\" ya da \"Telefonumu bul\" deyin'**
  String get voiceExamples;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Yeniden söyle'**
  String get voiceAgain;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Bu komutu tanımıyorum.'**
  String get voiceNotUnderstood;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Bu komuta uygun eşleşmiş cihaz yok.'**
  String get voiceNoDevice;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'{device} bunu yapamıyor.'**
  String voiceUnsupported(String device);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'\"{name}\" adlı bir uygulama bulunamadı.'**
  String voiceAppMissing(String name);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Kilitlendi'**
  String get voiceLocked;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'{seconds} saniye sonra kapanacak. Vazgeçmek için \"Kapatmayı iptal et\" deyin.'**
  String voiceShutdownIn(int seconds);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'{seconds} saniye sonra yeniden başlayacak. Vazgeçmek için \"Yeniden başlatmayı iptal et\" deyin.'**
  String voiceRestartIn(int seconds);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Kapatma iptal edildi'**
  String get voicePowerCancelled;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Bekleyen bir kapatma yok'**
  String get voiceNothingPending;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Ses %{volume}'**
  String voiceVolume(int volume);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Ses kapatıldı'**
  String get voiceMuted;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Telefon çalıyor'**
  String get voiceRinging;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'{app} açılıyor'**
  String voiceOpened(String app);

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Sesli komut için mikrofon izni verin. Telefonun ayarlarından verebilirsiniz.'**
  String get voiceNeedsMic;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonda konuşma tanıma hizmeti yok ya da kapalı.'**
  String get voiceUnavailable;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Telefonunuz bu dilde konuşmayı tanımıyor. Dil paketini telefonun ayarlarından indirin.'**
  String get voiceNoLanguage;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Bir şey duyamadım.'**
  String get voiceNoMatch;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Konuşma tanıma internete ulaşamadı.'**
  String get voiceNetwork;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Mikrofon şu anda başka bir işte.'**
  String get voiceBusy;

  /// Sesli komut (6.4)
  ///
  /// In tr, this message translates to:
  /// **'Konuşma tanınamadı. Yeniden deneyin.'**
  String get voiceFailed;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Parmak iziyle onay'**
  String get fingerTitle;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Parola yerine parmak izi'**
  String get fingerRowHint;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Kullanıcı adı ve parola yerine bu telefon onaylar'**
  String get fingerHint;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Onay'**
  String get fingerGroup;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Kapalı'**
  String get fingerOff;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Onay yolu'**
  String get fingerMethod;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Parmak izi veya telefon şifresi'**
  String get fingerAny;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Yalnız parmak izi'**
  String get fingerOnly;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonunuzun şifresini bilen başka biri varsa'**
  String get fingerOnlyHint;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Süre sınırı koyduğunuz bir bilgisayar var. O kişi telefonunuzun şifresini biliyorsa yalnız parmak izini seçin.'**
  String get fingerAdvice;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu Android sürümünde yalnız parmak izi çalışır'**
  String get fingerAnyMissing;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefonda kayıtlı parmak izi yok'**
  String get fingerOnlyMissing;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Önce telefonunuza ekran kilidi ya da parmak izi ekleyin'**
  String get fingerMissing;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarlar'**
  String get fingerComputers;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Parola bir daha sorulmaz'**
  String get fingerPcOn;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'İlk onayda parola bir kez sorulur'**
  String get fingerPcOff;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayar onayı kendi ekranında soruyor'**
  String get fingerPcPrompt;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayardaki uygulamayı güncelleyin'**
  String get fingerPcOld;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Şu an bağlı değil'**
  String get fingerPcOffline;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Aç'**
  String get fingerOpen;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Kapat'**
  String get fingerClose;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarlar parolayı bir kez daha soracak'**
  String get fingerChanged;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Bir kez sorulur, sonra parmak iziniz yeter.'**
  String get fingerOnce;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Parola ile onayla'**
  String get fingerUsePassword;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Parmak iziyle onay ayarı'**
  String get auditElevationKey;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda parmak izi ya da şifre'**
  String get auditByKey;

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'{name} için onayı aç'**
  String fingerSetup(String name);

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'{name} için açıldı'**
  String fingerOpened(String name);

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'{name} yeniden parola soracak'**
  String fingerClosed(String name);

  /// Parmak iziyle onay (7.6.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonun onayı doğrulanamadı'**
  String get auditWhySignature;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda'**
  String get helpOnPc;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda'**
  String get helpOnPhone;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'İki cihazda da'**
  String get helpOnBoth;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Geç'**
  String get guideSkip;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Başla'**
  String get guideStart;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Devam'**
  String get guideNext;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Sonra'**
  String get guideLater;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Kodu göster'**
  String get guideShowCode;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Sayfa {n} / {total}'**
  String guidePage(int n, int total);

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Hoş geldiniz'**
  String get guideWelcome;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarınızı telefondan, telefonunuzu bilgisayardan yönetin. Kurulumu birlikte yapalım.'**
  String get guideWelcomeBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Hangi cihaz yönetecek?'**
  String get guideDirection;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Birini seçin. Öbür yönü sonra da ekleyebilirsiniz.'**
  String get guideDirectionBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefon yönetsin'**
  String get guidePhoneControls;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu telefon yönetilsin'**
  String get guidePhoneControlled;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayar yönetsin'**
  String get guidePcControls;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bu bilgisayar yönetilsin'**
  String get guidePcControlled;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Yöneten'**
  String get guideController;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Yönetilen'**
  String get guideControlled;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Neler yapabilirsiniz?'**
  String get guideFeatures;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Fare ve klavye'**
  String get guideFxMouse;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Ses ve güç'**
  String get guideFxPower;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Öbür cihazın ekranını görün ve dokunarak kullanın.'**
  String get guideFxScreenBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Dosyalara bakın, açın, iki yönde de gönderin.'**
  String get guideFxFilesBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonunuz bilgisayarın faresi ve klavyesi olur.'**
  String get guideFxMouseBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Sesi kısın, bilgisayarı kilitleyin ya da kapatın.'**
  String get guideFxPowerBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonunuzun bildirimlerini bilgisayarda görün.'**
  String get guideFxNotesBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayara ve telefona günlük süre koyun.'**
  String get guideFxBalanceBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Yeni mesaj'**
  String get guideArtMessage;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Tatil.jpg'**
  String get guideArtPhoto;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Rapor.pdf'**
  String get guideArtReport;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Notlar.txt'**
  String get guideArtNotes;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Geldi'**
  String get guideArtArrived;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'45 dk'**
  String get guideArtMinutes;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'2 sa'**
  String get guideArtHours;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Kalan süre'**
  String get guideArtLeft;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Günlük süre'**
  String get guideArtDaily;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'İlk cihazınızı ekleyin'**
  String get guideFirst;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Uygulamayı açın ve kodu gösterin.'**
  String get guideOpenAndShow;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Aşağıdaki Kodu göster düğmesine basın.'**
  String get guidePressShow;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ekle’ye basıp kodu yazın.'**
  String get guideAddOnPc;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Cihaz ekle’ye dokunup kodu okutun.'**
  String get guideAddOnPhone;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefonda uygulama yoksa önce oraya kurun.'**
  String get guideInstallPhone;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Bilgisayarda uygulama yoksa önce oraya kurun.'**
  String get guideInstallPc;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Rehberi yeniden aç'**
  String get guideAgain;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Dört sayfalık tanıtım'**
  String get guideAgainHint;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Telefon uzaktan kontrole açılsın mı?'**
  String get guideEnableTitle;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Kod ancak açıkken gösterilir. Ayarlar’dan kapatabilirsiniz.'**
  String get guideEnableBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Aç'**
  String get guideEnableAction;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Henüz cihaz yok'**
  String get devicesFirstTitle;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'İlk cihazınızı eklemek iki adım sürer.'**
  String get devicesFirstBody;

  /// İlk açılış rehberi (8.0.0)
  ///
  /// In tr, this message translates to:
  /// **'Nasıl eklerim?'**
  String get devicesFirstHow;
}

class _RcLocalizationsDelegate extends LocalizationsDelegate<RcLocalizations> {
  const _RcLocalizationsDelegate();

  @override
  Future<RcLocalizations> load(Locale locale) {
    return SynchronousFuture<RcLocalizations>(lookupRcLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'tr'].contains(locale.languageCode);

  @override
  bool shouldReload(_RcLocalizationsDelegate old) => false;
}

RcLocalizations lookupRcLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return RcLocalizationsEn();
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
