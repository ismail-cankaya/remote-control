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
  String get discoveredSection => 'Ağda bulunanlar';

  @override
  String get addDevice => 'Cihaz ekle';

  @override
  String get hostLabel => 'IP adresi';

  @override
  String get portLabel => 'Port';

  @override
  String get codeLabel => 'Eşleştirme kodu';

  @override
  String get codeHint =>
      'PC\'de \"Ayarlar → Bu cihaz\" altında görünen 6 haneli kod';

  @override
  String get connect => 'Bağlan';

  @override
  String get scanQr => 'QR kodu tara';

  @override
  String get hostRequired => 'Adres gerekli';

  @override
  String get portInvalid => 'Port 1 ile 65535 arasında olmalı';

  @override
  String get codeInvalid => 'Kod 6 haneli olmalı';

  @override
  String get sasTitle => 'Doğrulama kodu';

  @override
  String get sasBody =>
      'Kod PC ekranındakiyle aynıysa onaylayın. Değilse iptal edin, araya biri girmiş olabilir.';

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
  String get errUnreachable =>
      'Cihaza ulaşılamadı. Açık olduğuna ve aynı ağda ya da VPN\'de bulunduğuna bakın.';

  @override
  String get errIdentityChanged =>
      'Cihazın kimliği değiştiği için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.';

  @override
  String get errRevoked =>
      'Bu cihazla eşleşme iptal edilmiş. Cihazı kaldırıp yeniden eşleştirin.';

  @override
  String get errCommitment =>
      'Güvenlik kontrolü başarısız oldu, araya biri girmiş olabilir. Güvendiğiniz bir ağda yeniden eşleştirin.';

  @override
  String get errRejected =>
      'Eşleştirme reddedildi ya da kodun süresi doldu. Cihazda yeni bir kod oluşturup yeniden deneyin.';

  @override
  String get errBusy =>
      'Cihaz şu an başka bir eşleştirmeyle meşgul. Biraz bekleyip yeniden deneyin.';

  @override
  String get errTimeout =>
      'Cihaz zamanında yanıt vermedi. Bağlantınızı denetleyip yeniden deneyin.';

  @override
  String get errClosed => 'Bağlantı koptu. Yeniden bağlanmayı deneyin.';

  @override
  String get errInvalidQr =>
      'Geçersiz QR kodu. Cihazın eşleştirme ekranındaki kodu okutun.';

  @override
  String get errUnexpected =>
      'Bir hata oluştu. Yeniden deneyin, düzelmezse uygulamayı yeniden başlatın.';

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
      'Telefonda \"Cihaz ekle\"ye dokunup QR kodu tarayın. İsterseniz IP adresini ve aşağıdaki kodu elle girin.';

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
      'Arka plan servisine bağlanılamadı. PC\'yi yeniden başlatın, düzelmezse uygulamayı yeniden kurun.';

  @override
  String get serviceRetry => 'Yeniden dene';

  @override
  String get pairingFailed => 'Eşleştirme tamamlanamadı';

  @override
  String get noPairedClients => 'Eşleşmiş kumanda yok';

  @override
  String get pairingExpired => 'Kodun süresi doldu';

  @override
  String pairingCodeValid(String time) {
    return 'Kod $time geçerli';
  }

  @override
  String sasApproveBody(String clientName) {
    return '$clientName bağlanmak istiyor. Kodlar aynıysa onaylayın, değilse reddedin.';
  }

  @override
  String revokeConfirm(String name) {
    return '$name cihazının erişimi iptal edilsin mi? Yeniden bağlanmak için eşleştirmeniz gerekir.';
  }

  @override
  String pairingCompleted(String name) {
    return '$name eşleştirildi';
  }

  @override
  String lastSeen(String time) {
    return 'Son görülme: $time';
  }

  @override
  String get panelProcessesTab => 'İşlemler';

  @override
  String get powerSection => 'Güç';

  @override
  String get actionShutdown => 'Kapat';

  @override
  String get actionRestart => 'Yeniden başlat';

  @override
  String get actionSleep => 'Uyku';

  @override
  String get actionHibernate => 'Hazırda beklet';

  @override
  String get actionLogoff => 'Oturumu kapat';

  @override
  String get actionLock => 'Kilitle';

  @override
  String get capNoSession => 'Oturum açık değil';

  @override
  String get capUnsupported => 'Bu bilgisayarda kullanılamıyor';

  @override
  String get confirmShutdownTitle => 'Bilgisayar kapatılsın mı?';

  @override
  String get confirmRestartTitle => 'Bilgisayar yeniden başlatılsın mı?';

  @override
  String get delayNow => 'Hemen';

  @override
  String get delay30s => '30 sn sonra';

  @override
  String get delay1m => '1 dk sonra';

  @override
  String get delay5m => '5 dk sonra';

  @override
  String get forceCloseApps => 'Açık uygulamaları zorla kapat';

  @override
  String get forceCloseAppsHint =>
      'Kaydedilmemiş işler kaybolur. Seçmezseniz açık bir uygulama kapanmayı engelleyebilir.';

  @override
  String get confirmSleepTitle => 'Bilgisayar uyutulsun mu?';

  @override
  String get confirmHibernateTitle => 'Bilgisayar hazırda bekletilsin mi?';

  @override
  String get cannotWakeWarning =>
      'Bilgisayarı telefondan uyandıramazsınız. Açmak için başına gitmeniz gerekir.';

  @override
  String get confirmLogoffTitle => 'Oturum kapatılsın mı?';

  @override
  String pendingShutdown(String time) {
    return 'Bilgisayar $time saatinde kapanacak';
  }

  @override
  String pendingRestart(String time) {
    return 'Bilgisayar $time saatinde yeniden başlayacak';
  }

  @override
  String get cancelShutdown => 'İptal et';

  @override
  String get shutdownScheduled => 'Kapatma zamanlandı';

  @override
  String get restartScheduled => 'Yeniden başlatma zamanlandı';

  @override
  String get shutdownCancelled => 'Kapatma iptal edildi';

  @override
  String get nothingToCancel => 'İptal edilecek kapatma yok';

  @override
  String get sleepStarted => 'Bilgisayar uyku moduna geçiyor';

  @override
  String get hibernateStarted => 'Bilgisayar hazırda bekletmeye geçiyor';

  @override
  String get logoffStarted => 'Oturum kapatılıyor';

  @override
  String get lockedDone => 'Bilgisayar kilitlendi';

  @override
  String get audioSection => 'Ses';

  @override
  String get muteAudio => 'Sesi kapat';

  @override
  String get unmuteAudio => 'Sesi aç';

  @override
  String get mediaPrevious => 'Önceki';

  @override
  String get mediaPlayPause => 'Oynat/Duraklat';

  @override
  String get mediaNext => 'Sonraki';

  @override
  String get mediaStop => 'Durdur';

  @override
  String get systemSection => 'Sistem';

  @override
  String get cpuLabel => 'İşlemci';

  @override
  String get memoryLabel => 'Bellek';

  @override
  String get uptimeLabel => 'Açık kalma süresi';

  @override
  String get batteryLabel => 'Pil';

  @override
  String get activeWindowLabel => 'Etkin pencere';

  @override
  String cpuCores(int cores) {
    return '$cores çekirdek';
  }

  @override
  String usedOfTotal(String used, String total) {
    return '$used / $total';
  }

  @override
  String freeOfTotal(String free, String total) {
    return '$free boş / $total';
  }

  @override
  String networkRates(String rx, String tx) {
    return '↓ $rx/sn · ↑ $tx/sn';
  }

  @override
  String batteryCharging(int percent) {
    return '%$percent · şarj oluyor';
  }

  @override
  String batteryLevel(int percent) {
    return '%$percent';
  }

  @override
  String uptimeDays(int days, int hours) {
    return '$days gün $hours sa';
  }

  @override
  String uptimeHours(int hours, int minutes) {
    return '$hours sa $minutes dk';
  }

  @override
  String uptimeMinutes(int minutes) {
    return '$minutes dk';
  }

  @override
  String reconnectingAttempt(int n) {
    return 'Yeniden bağlanıyor… Deneme $n';
  }

  @override
  String get screenReconnecting => 'Bağlantı koptu, yeniden bağlanıyor…';

  @override
  String get screenInterrupted => 'Yayın kesildi';

  @override
  String get screenRestart => 'Yeniden başlat';

  @override
  String get retryNow => 'Şimdi dene';

  @override
  String get reconnect => 'Yeniden bağlan';

  @override
  String removeDeviceConfirm(String name) {
    return '$name kaldırılsın mı? Yeniden kullanmak için eşleştirmeniz gerekir.';
  }

  @override
  String get removeAction => 'Kaldır';

  @override
  String get errPairingFailed =>
      'Eşleştirme yarıda kaldı. Yeniden deneyin, düzelmezse iki uygulamayı da güncelleyin.';

  @override
  String get errNotPaired =>
      'Cihaz bu kumandayı artık tanımıyor. Cihazı kaldırıp yeniden eşleştirin.';

  @override
  String get errVersion =>
      'İki cihazdaki sürümler uyuşmuyor. İkisini de güncelleyin.';

  @override
  String get errBadRequest =>
      'Cihaz isteği anlamadı. İki uygulamayı da güncelleyin.';

  @override
  String get errPermission =>
      'Cihaz buna izin vermedi. Gerekli izni cihazda verip yeniden deneyin.';

  @override
  String get errNotFound =>
      'Cihazda bulunamadı, silinmiş ya da taşınmış olabilir. Listeyi yenileyin.';

  @override
  String get errConflict =>
      'Aynı adla bir öğe var ya da başka bir işlem sürüyor. Biraz bekleyip yeniden deneyin.';

  @override
  String get errUnavailable =>
      'Cihaz bunu şu an yapamıyor. Biraz sonra yeniden deneyin.';

  @override
  String get errNoSession =>
      'PC\'de oturum açık değil. Önce PC\'de oturum açın.';

  @override
  String get errInternal =>
      'Cihazda bir hata oluştu. Yeniden deneyin, düzelmezse cihazdaki uygulamayı yeniden başlatın.';

  @override
  String get errProtocol =>
      'Cihazın yanıtı anlaşılamadı. İki uygulamayı da güncelleyin.';

  @override
  String get clientNameHint => 'Bağlandığınız cihazlarda bu adla görünürsünüz.';

  @override
  String get save => 'Kaydet';

  @override
  String get refresh => 'Yenile';

  @override
  String get searchProcesses => 'İşlem ara';

  @override
  String get sortByCpu => 'İşlemci';

  @override
  String get sortByMemory => 'Bellek';

  @override
  String get noMatchingProcess => 'Eşleşen işlem yok';

  @override
  String processDetail(int pid, String cpu, String memory) {
    return 'PID $pid · %$cpu · $memory';
  }

  @override
  String get killProcess => 'Sonlandır';

  @override
  String confirmKillTitle(String name) {
    return '$name sonlandırılsın mı?';
  }

  @override
  String get confirmKillBody => 'Kaydedilmemiş işler kaybolabilir.';

  @override
  String get processKilled => 'İşlem sonlandırıldı';

  @override
  String get panelFilesTab => 'Dosyalar';

  @override
  String get filesRoots => 'Bu bilgisayar';

  @override
  String get filesUp => 'Üst klasör';

  @override
  String get filesSort => 'Sırala';

  @override
  String get filesSortName => 'Ada göre';

  @override
  String get filesSortSize => 'Boyuta göre';

  @override
  String get filesSortDate => 'Tarihe göre';

  @override
  String get filesNewFolder => 'Yeni klasör';

  @override
  String get filesCreate => 'Oluştur';

  @override
  String get filesRename => 'Yeniden adlandır';

  @override
  String get filesSave => 'Kaydet';

  @override
  String get filesDelete => 'Sil';

  @override
  String get filesSearch => 'Ara';

  @override
  String filesSearchIn(String folder) {
    return '$folder içinde ara';
  }

  @override
  String get filesSearchHint => 'Dosya adını ya da bir parçasını yazın.';

  @override
  String get filesSearching => 'Aranıyor… En çok 20 saniye sürer.';

  @override
  String get filesSearchNone => 'Eşleşen dosya ya da klasör yok';

  @override
  String get filesSearchNoneSoFar =>
      'Aramanın süresi doldu, bir şey bulunamadı. Bir klasörün içinde arayın.';

  @override
  String get filesSearchMore =>
      'Çok fazla sonuç çıktı. Adın daha uzun bir parçasını yazın ya da bir klasörün içinde arayın.';

  @override
  String get filesOpenFolder => 'Klasörünü aç';

  @override
  String get filesDownloadFolder => 'Klasörü indir';

  @override
  String get transferListing => 'Dosyalar listeleniyor';

  @override
  String transferFolderFiles(int done, int total) {
    return '$done / $total dosya';
  }

  @override
  String transferFolderSkipped(int count) {
    return '$count öğe atlandı';
  }

  @override
  String transferFolderListCut(String folder) {
    return '“$folder” klasöründe çok fazla öğe var. Hiçbir şey indirilmedi.';
  }

  @override
  String transferFolderTooBig(String max) {
    return 'Klasörde $max dosyadan fazla var. Alt klasörleri ayrı ayrı indirin.';
  }

  @override
  String get filesDownload => 'İndir';

  @override
  String get filesName => 'Ad';

  @override
  String get filesNameEmpty => 'Ad boş olamaz';

  @override
  String get filesNameInvalid =>
      'Ad şu karakterleri içeremez: \\ / : * ? \" < > |';

  @override
  String get filesNameTrailing => 'Ad nokta veya boşlukla bitemez';

  @override
  String filesConfirmDeleteOne(String name) {
    return '“$name” silinsin mi?';
  }

  @override
  String filesConfirmDeleteMany(int count) {
    return '$count öğe silinsin mi?';
  }

  @override
  String get filesDeleteToBin =>
      'Öğeler PC\'nin Geri Dönüşüm Kutusu\'na taşınır.';

  @override
  String get filesPermanentTitle => 'Kalıcı olarak silinecek';

  @override
  String get filesPermanentBody =>
      'PC\'de oturum açık olmadığı için Geri Dönüşüm Kutusu kullanılamıyor. Öğeler kalıcı olarak silinir, geri alamazsınız.';

  @override
  String get filesPermanentAction => 'Kalıcı olarak sil';

  @override
  String get filesDeleted => 'Silindi';

  @override
  String get filesDeleteFailedTitle => 'Bazı öğeler silinemedi';

  @override
  String get filesOk => 'Tamam';

  @override
  String filesSelected(int count) {
    return '$count seçili';
  }

  @override
  String get filesDeleteSelected => 'Seçilenleri sil';

  @override
  String get filesClearSelection => 'Seçimi kaldır';

  @override
  String get filesTruncated =>
      'Klasörde çok fazla öğe var. İlk 10.000 öğe gösteriliyor.';

  @override
  String get filesEmpty => 'Klasör boş';

  @override
  String get filesFolderCreated => 'Klasör oluşturuldu';

  @override
  String get filesRenamed => 'Ad değiştirildi';

  @override
  String filesDriveSpace(String free, String total) {
    return '$free boş / $total';
  }

  @override
  String get filesErrPermission => 'Bu klasöre erişim izni yok';

  @override
  String get filesErrNotFound => 'Klasör bulunamadı';

  @override
  String get filesCodePermission => 'Erişim izni yok';

  @override
  String get filesCodeNotFound => 'Bulunamadı';

  @override
  String get filesCodeUnavailable => 'Şu an yapılamıyor';

  @override
  String get filesCodeOther => 'Silinemedi';

  @override
  String get filesUpload => 'Yükle';

  @override
  String get transfersTitle => 'Aktarımlar';

  @override
  String get transfersEmpty => 'Aktarım yok';

  @override
  String get transfersClear => 'Bitenleri temizle';

  @override
  String get transferQueued => 'Bekliyor';

  @override
  String get transferRunning => 'Sürüyor';

  @override
  String get transferPaused => 'Duraklatıldı';

  @override
  String get transferDone => 'Tamamlandı';

  @override
  String get transferFailed => 'Hata';

  @override
  String get transferResume => 'Devam et';

  @override
  String get transferRetry => 'Yeniden dene';

  @override
  String get transferRemove => 'Kaldır';

  @override
  String get transferOverwrite => 'Üzerine yaz';

  @override
  String get transferSkip => 'Atla';

  @override
  String get transferConflict => 'PC\'de bu adla bir dosya var';

  @override
  String get transferRestarted =>
      'Dosya PC\'de değiştiği için baştan indirildi';

  @override
  String transferSavedTo(String path) {
    return 'Kaydedildi: $path';
  }

  @override
  String transferAdded(String name) {
    return '$name aktarım listesine eklendi';
  }

  @override
  String transferAddedMany(int count) {
    return '$count dosya aktarım listesine eklendi';
  }

  @override
  String transferProgress(String done, String total) {
    return '$done / $total';
  }

  @override
  String get confirmKillShellBody =>
      'Masaüstü ve görev çubuğu kapanır, geri açmak için PC\'nin başına gitmeniz gerekebilir. Kaydedilmemiş işler kaybolabilir.';

  @override
  String get permissionsTitle => 'İzinler';

  @override
  String permissionsEntrySubtitle(int granted, int total) {
    return '$granted/$total izin verildi';
  }

  @override
  String get permissionGranted => 'Verildi';

  @override
  String get permissionGrant => 'Ver';

  @override
  String get permAccessibility => 'Erişilebilirlik hizmeti';

  @override
  String get permAccessibilityHint =>
      'Geri, ana ekran, son uygulamalar ve kilitleme için gerekir. Ekranınızı okumaz.';

  @override
  String get permAllFiles => 'Tüm dosyalara erişim';

  @override
  String get permAllFilesHint =>
      'Telefondaki dosyaları bilgisayardan açmak için gerekir.';

  @override
  String get permNotificationPolicy => 'Rahatsız Etmeyin erişimi';

  @override
  String get permNotificationPolicyHint =>
      'Telefonu bilgisayardan sessize almak için gerekir.';

  @override
  String get permBatteryOptimization => 'Pil kısıtlamasından muaf';

  @override
  String get permBatteryOptimizationHint =>
      'Ekran kapanınca bağlantı kopmasın diye gerekir.';

  @override
  String get permNotifications => 'Bildirimler';

  @override
  String get permNotificationsHint =>
      'Uzaktan kontrol açıkken bildirimde Durdur düğmesi görünür.';

  @override
  String get agentSwitchTitle => 'Bu telefonu uzaktan kontrole aç';

  @override
  String agentRunning(int connections) {
    return 'Açık · $connections bağlı cihaz';
  }

  @override
  String get agentStopped => 'Kapalı';

  @override
  String get capNoPermission => 'Telefonda izin verilmedi';

  @override
  String get modelLabel => 'Model';

  @override
  String get batteryHealthGood => 'İyi';

  @override
  String get batteryHealthOverheat => 'Aşırı ısınmış';

  @override
  String get batteryHealthDead => 'Arızalı';

  @override
  String get batteryHealthOverVoltage => 'Aşırı gerilim';

  @override
  String get batteryHealthCold => 'Soğuk';

  @override
  String get batteryHealthUnknown => 'Bilinmiyor';

  @override
  String get androidSection => 'Telefon';

  @override
  String get androidNoAccessibility =>
      'Telefonda erişilebilirlik izni verilmedi';

  @override
  String get androidNoNotificationPolicy =>
      'Telefonda Rahatsız Etmeyin erişimi verilmedi';

  @override
  String get gaBack => 'Geri';

  @override
  String get gaHome => 'Ana ekran';

  @override
  String get gaRecents => 'Son uygulamalar';

  @override
  String get gaNotifications => 'Bildirimler';

  @override
  String get gaQuickSettings => 'Hızlı ayarlar';

  @override
  String get gaPowerDialog => 'Güç menüsü';

  @override
  String get gaLockScreen => 'Ekranı kilitle';

  @override
  String get streamMedia => 'Medya';

  @override
  String get streamRing => 'Zil';

  @override
  String get streamNotification => 'Bildirim';

  @override
  String get streamAlarm => 'Alarm';

  @override
  String get streamCall => 'Arama';

  @override
  String get ringerNormal => 'Normal';

  @override
  String get ringerVibrate => 'Titreşim';

  @override
  String get ringerSilent => 'Sessiz';

  @override
  String get ringerLabel => 'Zil kipi';

  @override
  String get filesNoBinBody =>
      'Bu cihazda geri dönüşüm kutusu yok. Öğeler kalıcı olarak silinir, geri alamazsınız.';

  @override
  String get filesPermanentNoBinBody =>
      'Öğeler kalıcı olarak silinir, geri alamazsınız.';

  @override
  String get panelScreenTab => 'Ekran';

  @override
  String screenMonitorLabel(int n, int width, int height) {
    return 'Monitör $n · $width×$height';
  }

  @override
  String get screenPrimary => 'birincil';

  @override
  String get screenMonitor => 'Monitör';

  @override
  String get screenQuality => 'Kalite';

  @override
  String get screenQualityLow => 'Düşük';

  @override
  String get screenQualityMedium => 'Orta';

  @override
  String get screenQualityHigh => 'Yüksek';

  @override
  String get screenStart => 'Yayını başlat';

  @override
  String get screenStop => 'Durdur';

  @override
  String get screenConnecting => 'Bağlanılıyor…';

  @override
  String screenStats(int fps, int ms) {
    return '$fps fps · $ms ms';
  }

  @override
  String get screenModeDirect => 'Doğrudan';

  @override
  String get screenModeTouchpad => 'Touchpad';

  @override
  String get screenKeyboard => 'Klavye';

  @override
  String get screenTabHint =>
      'PC\'nin ekranını görün, faresini ve klavyesini buradan kullanın.';

  @override
  String get screenSecureDesktop =>
      'PC\'de kilit ekranı ya da yönetici sorusu açık. Görmek için yönetici onayı gerekir.';

  @override
  String get screenElevationNeeded => 'Yönetici kontrolü için onay gerekli';

  @override
  String get screenElevatedWindow =>
      'Öndeki pencere yönetici olarak çalışıyor. Kontrol etmek için onay gerekir.';

  @override
  String get screenElevate => 'Onay ver';

  @override
  String get adminMode => 'Yönetici Modu';

  @override
  String get adminModeHint =>
      'Korunan işlemler ve yönetici pencereleri için gerekir';

  @override
  String get adminModeLocalHint =>
      'Bu ayarları ve eşleşmeleri değiştirmek için gerekir';

  @override
  String adminModeMinutesLeft(int n) {
    return 'Açık. İşlem yapmazsanız $n dk sonra kapanır';
  }

  @override
  String adminModeSecondsLeft(int n) {
    return 'Açık. İşlem yapmazsanız $n sn sonra kapanır';
  }

  @override
  String get adminModeEndedStream => 'Yönetici Modu kapandı. Yayın sürüyor';

  @override
  String get auditTitle => 'Denetim günlüğü';

  @override
  String get auditRefresh => 'Yenile ve doğrula';

  @override
  String get auditOlder => 'Daha eskileri göster';

  @override
  String get auditEmpty => 'Kayıt yok';

  @override
  String get auditEnd => 'Kayıtlar 180 gün saklanır';

  @override
  String get auditDevice => 'Cihaz';

  @override
  String get auditAllDevices => 'Bütün cihazlar';

  @override
  String get auditResult => 'Sonuç';

  @override
  String get auditAllResults => 'Bütün sonuçlar';

  @override
  String get auditAllDates => 'Bütün tarihler';

  @override
  String get auditClearDates => 'Tarih süzgecini kaldır';

  @override
  String get auditAllowed => 'İzin verildi';

  @override
  String get auditDenied => 'Reddedildi';

  @override
  String get auditFailed => 'Başarısız';

  @override
  String get auditIntact => 'Günlük değiştirilmemiş';

  @override
  String auditIntactHint(int n) {
    return '$n kayıt doğrulandı';
  }

  @override
  String get auditTampered => 'Günlük değiştirilmiş olabilir';

  @override
  String get auditAccept => 'Günlüğü bilerek sıfırladım';

  @override
  String auditProblemChanged(int id) {
    return '$id numaralı kaydın içeriği değiştirilmiş.';
  }

  @override
  String auditProblemMissingOne(int id) {
    return '$id numaralı kayıt silinmiş.';
  }

  @override
  String auditProblemMissing(int from, int to) {
    return '$from ile $to arasındaki kayıtlar silinmiş.';
  }

  @override
  String get auditProblemRewritten =>
      'Bu cihazın daha önce gördüğü son kayıt günlükte yok ya da farklı.';

  @override
  String get auditProblemUnknown => 'Bilinmeyen bir tutarsızlık var.';

  @override
  String get auditElevationBegin => 'Yönetici Modu açma';

  @override
  String get auditElevationEnd => 'Yönetici Modu kapandı';

  @override
  String get auditSettings => 'Cihaz ayarını değiştirme';

  @override
  String get auditPairing => 'Yeni cihaz eşleştirme';

  @override
  String get auditRevoke => 'Eşleşmeyi kaldırma';

  @override
  String get auditAutomationSave => 'Otomasyon kaydetme';

  @override
  String get auditAutomationRemove => 'Otomasyon silme';

  @override
  String get auditRead => 'Denetim günlüğünü okuma';

  @override
  String get auditVerified => 'Denetim günlüğünü doğrulama';

  @override
  String get auditShutdown => 'Bilgisayarı kapatma';

  @override
  String get auditRestart => 'Yeniden başlatma';

  @override
  String get auditPowerCancel => 'Kapatmayı iptal etme';

  @override
  String get auditSleep => 'Uyku';

  @override
  String get auditHibernate => 'Hazırda bekletme';

  @override
  String get auditLogoff => 'Oturumu kapatma';

  @override
  String get auditLock => 'Ekranı kilitleme';

  @override
  String get auditKill => 'İşlem sonlandırma';

  @override
  String get auditLaunch => 'Uygulama başlatma';

  @override
  String get auditWindowClose => 'Pencere kapatma';

  @override
  String get auditClipRead => 'Panoyu okuma';

  @override
  String get auditClipWrite => 'Panoya yazma';

  @override
  String get auditMkdir => 'Klasör oluşturma';

  @override
  String get auditRename => 'Yeniden adlandırma';

  @override
  String get auditDelete => 'Dosya silme';

  @override
  String get auditScreen => 'Ekran yayını başlatma';

  @override
  String get auditPad => 'Oyun kolu açma';

  @override
  String get auditWhyAdmin => 'Yönetici Modu kapalıydı';

  @override
  String get auditWhyPassword => 'Yanlış parola';

  @override
  String get auditWhyLocked => 'Çok fazla yanlış deneme';

  @override
  String get auditWhyIdle => 'Süre doldu';

  @override
  String get auditWhyEnded => 'Kullanıcı kapattı';

  @override
  String get auditWhyDisconnected => 'Bağlantı koptu';

  @override
  String get auditWhyRevoked => 'Eşleşme kaldırıldı';

  @override
  String get auditWhyUserChanged => 'Windows kullanıcısı değişti';

  @override
  String get strictMode => 'Sıkı mod';

  @override
  String get strictModeHint =>
      'Uzaktan yapılan her işlem için Yönetici Modu gerekir.';

  @override
  String get strictModeRemote =>
      'Bu bilgisayarda sıkı mod açık. Devam etmek için Yönetici Modu\'nu açın.';

  @override
  String get strictModeOnPc => 'Yalnız bilgisayardan değiştirilir';

  @override
  String get settingOn => 'Açık';

  @override
  String get settingOff => 'Kapalı';

  @override
  String get adminModeOpen => 'Yönetici Modu\'nu aç';

  @override
  String get screenStopAdmin => 'Yönetici Modu kapandığı için bitti';

  @override
  String get remotePcSettings => 'Bilgisayarın ayarları';

  @override
  String get remotePcSettingsHint => 'Değiştirmek için Yönetici Modu gerekir.';

  @override
  String get thisDeviceMark => 'Bu cihaz';

  @override
  String get revokeSelfBody =>
      'Bu cihaz bilgisayarı artık yönetemez ve bilgisayar listeden çıkar.';

  @override
  String get elevationIdle => 'Yönetici Modu süresi';

  @override
  String get elevationIdleHint => 'İşlem yapmazsanız bu süre sonunda kapanır';

  @override
  String elevationIdleMinutes(int n) {
    return '$n dk';
  }

  @override
  String get errAdminRequired => 'Bu işlem için Yönetici Modu\'nu açın.';

  @override
  String get elevationTitle => 'Yönetici Modu';

  @override
  String get elevationPasswordBody =>
      'PC\'de oturumu açık olan kişinin Windows parolasını girin. Parola saklanmaz.';

  @override
  String get elevationPasswordLabel => 'Windows parolası';

  @override
  String get elevationConfirm => 'Onayla';

  @override
  String elevationBadPassword(int remaining) {
    return 'Parola yanlış. Kalan deneme: $remaining';
  }

  @override
  String elevationLockedOut(int minutes, int seconds) {
    return 'Çok fazla yanlış deneme oldu. $minutes dk $seconds sn sonra yeniden deneyin.';
  }

  @override
  String get elevationPromptBody =>
      'PC\'nin başındaki kişi soruya \"Evet\" demeli.';

  @override
  String elevationWaiting(int seconds) {
    return 'PC\'de onay bekleniyor… $seconds sn';
  }

  @override
  String get elevationRejected => 'PC\'de reddedildi';

  @override
  String get elevationTimeout => 'PC\'de yanıt verilmedi';

  @override
  String get elevationNoSession => 'PC\'de oturum açık değil';

  @override
  String get screenErrBusy => 'Başka bir ekran yayını sürüyor';

  @override
  String get screenErrUnsupported =>
      'Bu bilgisayarda ekran yayını kullanılamıyor';

  @override
  String get screenErrEncoder => 'PC\'de görüntü kodlayıcısı açılamadı';

  @override
  String get screenStopClient => 'Yayın durduruldu';

  @override
  String get screenStopConnection => 'Bağlantı koptu';

  @override
  String get screenStopIce => 'Görüntü bağlantısı koptu';

  @override
  String get screenStopSession => 'PC\'de oturum değişti';

  @override
  String get screenStopHelper => 'PC\'deki ekran yardımcısı kapandı';

  @override
  String get screenStopPaused => 'Uygulama arka plana geçtiği için yayın durdu';

  @override
  String get screenStopError => 'Yayın bir hata nedeniyle durdu';

  @override
  String get elevationMethodSection => 'Yönetici kontrolü onayı';

  @override
  String get elevationMethodHint =>
      'Yönetici pencerelerini uzaktan kontrol etmeden önce sorulur.';

  @override
  String get elevationMethodPassword => 'Windows parolası';

  @override
  String get elevationMethodPasswordHint =>
      'Bağlanan kişi bu PC\'nin Windows parolasını girer';

  @override
  String get elevationMethodPrompt => 'PC\'de onay';

  @override
  String get elevationMethodPromptHint =>
      'PC\'nin başındaki kişi 60 saniye içinde onaylar';

  @override
  String settingSaveFailed(String error) {
    return 'Ayar kaydedilemedi: $error';
  }

  @override
  String get screenCaptureFailed =>
      'Klavye yakalanamadı. Sistem kısayolları bu PC\'de çalışır.';

  @override
  String get screenCaptureStart => 'Klavyeyi yakala';

  @override
  String get screenCaptureStop => 'Klavyeyi bırak';

  @override
  String get screenCaptureHint => 'Bırakmak için sağ Ctrl';

  @override
  String get screenLockPc => 'Karşı PC\'yi kilitle';

  @override
  String get screenSendSas => 'Ctrl+Alt+Del gönder';

  @override
  String get errSasNotAllowed =>
      'Karşı PC\'de izin kapalı. O PC\'de Ayarlar → Bu PC\'ye erişim bölümünden açın.';

  @override
  String get errSasUnsupported =>
      'Karşı PC\'deki sürüm bunu desteklemiyor. O PC\'yi güncelleyin.';

  @override
  String get allowSas => 'Uzaktan Ctrl+Alt+Del';

  @override
  String get allowSasHint =>
      'Başka bir PC\'den gönderilebilir. Bir Windows ayarı değişir, kapatınca geri alınır.';

  @override
  String get screenSelf => 'Bu PC\'nin kendi ekranı kontrol edilemez.';

  @override
  String get screenFullscreen => 'Tam ekran';

  @override
  String get screenExitFullscreen => 'Tam ekrandan çık';

  @override
  String get screenZoom => 'Yakınlaştırma';

  @override
  String get screenZoomHide => 'Yakınlaştırma düğmelerini gizle';

  @override
  String get screenZoomIn => 'Yakınlaştır';

  @override
  String get screenZoomOut => 'Uzaklaştır';

  @override
  String get screenZoomFit => 'Sığdır';

  @override
  String get screenZoomFill => 'Doldur';

  @override
  String get screenZoomFollow => 'Fareyi takip';

  @override
  String get screenZoomFixed => 'Sabit alan';

  @override
  String get screenZoomSelect => 'Alan seç';

  @override
  String get screenZoomSelectHint => 'Büyütmek istediğiniz yeri çerçeveleyin';

  @override
  String get screenZoomFixedNow => 'Sabit alana geçildi';

  @override
  String screenCursorAway(int screen) {
    return 'Fare $screen. ekranda';
  }

  @override
  String get screenCursorGo => 'O ekrana geç';

  @override
  String get screenZoomMap => 'Görünen alan';

  @override
  String get screenKeysHide => 'Kısayol tuşlarını gizle';

  @override
  String get screenKeysShow => 'Kısayol tuşlarını göster';

  @override
  String get screenMenu => 'Menü';

  @override
  String get screenAdminConnect => 'Yönetici olarak bağlan';

  @override
  String get screenAdminConnectHint =>
      'PC\'deki \"ekran izleniyor\" yazısı kapanır. Bağlanırken onay istenir.';

  @override
  String get screenErrIndicatorNotAllowed =>
      'PC bu yazıyı gizlemeye izin vermiyor. PC\'de Ayarlar → Bu PC\'ye erişim bölümünden izin verin.';

  @override
  String get screenIndicatorHidden => 'PC\'deki gösterge kapatıldı';

  @override
  String get allowHiddenIndicator =>
      'Yönetici bağlantısında göstergeyi gizleme';

  @override
  String get allowHiddenIndicatorHint =>
      '\"Ekran izleniyor\" yazısı gizlenebilir. Her bağlantı günlüğe yazılır.';

  @override
  String get screenShareSection => 'Ekran paylaşımı';

  @override
  String get keepSharing => 'Ekran paylaşımını açık tut';

  @override
  String get keepSharingHint =>
      'Bir kez onaylarsınız, sonraki bağlantılarda sorulmaz. Ekran kaydı simgesi açık kalır.';

  @override
  String get autoConsent => 'Ekran kaydı onayını otomatik ver';

  @override
  String get autoConsentHint =>
      'PC ekranı isteyince onay kendiliğinden verilir. Erişilebilirlik izni gerekir.';

  @override
  String get autoConsentNeedsAccessibility => 'Erişilebilirlik izni kapalı';

  @override
  String screenSettingSaveFailed(String error) {
    return 'Ayar kaydedilemedi: $error';
  }

  @override
  String get screenConsentPending => 'Telefonda onay bekleniyor';

  @override
  String get screenConsentAuto => 'Otomatik onay deneniyor…';

  @override
  String get screenErrConsentDenied =>
      'Telefonda ekran kaydı onayı reddedildi.';

  @override
  String get screenErrConsentTimeout =>
      'Telefonda 60 saniye içinde onay verilmedi.';

  @override
  String get screenStopProjectionRevoked =>
      'Ekran paylaşımı telefonda durduruldu.';

  @override
  String get androidBack => 'Geri';

  @override
  String get androidHome => 'Ana ekran';

  @override
  String get androidRecents => 'Son uygulamalar';

  @override
  String get androidNotifications => 'Bildirimler';

  @override
  String get androidLock => 'Kilitle';

  @override
  String get sectionOverview => 'Genel bakış';

  @override
  String get sectionKeys => 'Telefon tuşları';

  @override
  String get sectionAudio => 'Ses ve medya';

  @override
  String get presenceConnected => 'Bağlı';

  @override
  String get presenceOnNetwork => 'Ağda görünüyor';

  @override
  String get presenceNotSeen => 'Ağda görünmüyor';

  @override
  String get presenceUnknown => 'Durum bilinmiyor';

  @override
  String get presenceWifiConnected => 'Wi-Fi ile bağlı';

  @override
  String get presenceWifi => 'Wi-Fi';

  @override
  String get presenceSearching => 'Aranıyor…';

  @override
  String get presenceUnreachable => 'Ulaşılamıyor';

  @override
  String get presenceBluetooth => 'Bluetooth';

  @override
  String get presenceBluetoothPaired => 'Wi-Fi\'de yok, Bluetooth\'la eşli';

  @override
  String get settingsTitle => 'Ayarlar';

  @override
  String get settingsLook => 'Görünüm';

  @override
  String get settingsApp => 'Uygulama';

  @override
  String get settingsAppHint => 'Ad, açılış, dosyalar';

  @override
  String get settingsConnection => 'Bağlantı';

  @override
  String get settingsConnectionHint => 'Yeniden bağlanma, ağ, adres';

  @override
  String get settingsScreen => 'Ekran ve kontrol';

  @override
  String get settingsScreenHint => 'Kalite ve kontrol';

  @override
  String settingsDevicesHint(int count) {
    return '$count eşleşmiş cihaz';
  }

  @override
  String get settingsAccessPc => 'Bu PC\'ye erişim';

  @override
  String get settingsAccessPhone => 'Bu telefona erişim';

  @override
  String get settingsAccessPcHint => 'Kumandalar ve yönetici onayı';

  @override
  String get settingsAccessPhoneHint => 'Kumandalar, izinler, ekran paylaşımı';

  @override
  String get settingsAbout => 'Hakkında';

  @override
  String settingsAboutHint(String version) {
    return 'Sürüm $version';
  }

  @override
  String get goBack => 'Geri';

  @override
  String get lookMode => 'Mod';

  @override
  String get lookSystem => 'Sistem';

  @override
  String get lookLight => 'Aydınlık';

  @override
  String get lookDark => 'Karanlık';

  @override
  String get lookTheme => 'Tema';

  @override
  String get themeClassic => 'Klasik';

  @override
  String get themeGraphite => 'Grafit';

  @override
  String get themeNight => 'Gece';

  @override
  String get themeForest => 'Orman';

  @override
  String get themeAmber => 'Kehribar';

  @override
  String get menuTitle => 'Menü';

  @override
  String get menuClose => 'Menüyü kapat';

  @override
  String get menuPickDevice => 'Cihaz seçince işlevleri burada görünür.';

  @override
  String get lockTitle => 'Ayar kilidi';

  @override
  String get lockOff => 'Kapalı';

  @override
  String get lockWaiting => 'Onay bekleniyor';

  @override
  String lockOnFor(String names) {
    return 'Kilitli: $names';
  }

  @override
  String get lockBody =>
      'Seçilen hesap ekrandayken uzaktan kontrol ayarları ve eşleşmeler yalnız ebeveyn parolasıyla değişir.';

  @override
  String get lockAccounts => 'Hangi hesaplarda?';

  @override
  String get lockAsk => 'Onay iste';

  @override
  String lockWaitingBody(String device) {
    return '$device üzerinde Uzaktan Kontrol\'ü açın ve ebeveyn parolasıyla onaylayın. Sonraki değişiklikler sorulmaz.';
  }

  @override
  String get lockDenied => 'Onay verilmedi, hiçbir şey değişmedi';

  @override
  String get lockOther => 'Kilidi başka bir cihaz yönetiyor';

  @override
  String lockManagedBy(String device) {
    return 'Kilidi $device yönetiyor';
  }

  @override
  String get lockManagedByBody =>
      'Kilidi o cihazdan ya da bilgisayarda ebeveyn parolasıyla kaldırabilirsiniz.';

  @override
  String lockManagerGone(String device) {
    return 'Kilidi kuran $device artık eşleşmiş değil. Onay isterseniz kilidi bu cihaz yönetir.';
  }

  @override
  String get lockNoAccount => 'Kilitlenecek hesap yok';

  @override
  String get lockNoAccountBody =>
      'Bu bilgisayardaki hesapların hepsi yönetici. Standart bir hesap açın ya da kendi hesabınızı Dijital denge\'den Birine ver ile verin.';

  @override
  String get lockUnavailable => 'Cihaza ulaşılamıyor';

  @override
  String get lockOwnHint =>
      'Birine verdiğinizde kilitlenir, geri alınca açılır';

  @override
  String get lockOwnSetup =>
      'Kendi hesabınız, Dijital denge\'de ilk kez Birine ver\'e dokunduktan sonra burada görünür.';

  @override
  String get lockAdminTitle => 'Bu hesap yönetici';

  @override
  String get lockAdminBody =>
      'Bilgisayarı verdiğiniz kişi bu hesapta uzaktan kontrolü kaldırabilir. Kilidin sağlam olması için ona standart bir hesap açın.';

  @override
  String get lockAdminSteps =>
      '1. Windows Ayarlar → Hesaplar → Diğer kullanıcılar → Hesap ekle\'yi açın.\n2. Hesap türü Standart kullanıcı kalsın.\n3. Bilgisayarı verirken o hesaba geçin.\n4. Bu sayfada o hesabı seçin.';

  @override
  String lockAskOwn(String account) {
    return '$account yalnız başkasına verildiğinde kilitlenir.';
  }

  @override
  String lockAsking(String device) {
    return '$device izin istiyor';
  }

  @override
  String get lockAskingRow => 'İzin istiyor';

  @override
  String get lockPermit => '10 dk izin ver';

  @override
  String get lockPermitHint =>
      'Kilitli yerler açılır, süre bitince yeniden kilitlenir';

  @override
  String lockPermitLeft(String left) {
    return 'İzin sürüyor, $left';
  }

  @override
  String get lockPermitEnd => 'Bitir';

  @override
  String get lockCode => 'Kurtarma kodu';

  @override
  String get lockCodeMissing =>
      'Yöneten cihaz kaybolursa kilidi bu kod açar. Henüz almadınız.';

  @override
  String get lockCodeSaved => 'Yöneten cihaz kaybolursa kilidi bu kod açar';

  @override
  String get lockCodeGet => 'Kodu al';

  @override
  String get lockCodeRenew => 'Yenile';

  @override
  String get lockCodeRenewAsk => 'Yeni kod alınsın mı?';

  @override
  String get lockCodeRenewBody => 'Eski kod artık çalışmaz.';

  @override
  String get lockCodeWrite => 'Kurtarma kodunu yazın';

  @override
  String get lockCodeWriteBody =>
      'Yöneten cihaz kaybolursa kilidi bu kod açar. Bir daha gösterilmez.';

  @override
  String get lockCodeDone => 'Yazdım, bitir';

  @override
  String get lockManagers => 'Kilidi yönetenler';

  @override
  String get lockManagerSelf => 'Bu cihaz';

  @override
  String get lockManagerAdd => 'Yedek yönetici ekle';

  @override
  String get lockManagerAddHint =>
      'Seçtiğiniz cihaz da izin verebilir ve kilidi kaldırabilir';

  @override
  String get lockManagerNone => 'Eklenecek başka eşleşmiş cihaz yok';

  @override
  String lockManagerRemove(String device) {
    return '$device artık yönetmesin mi?';
  }

  @override
  String lockLockedTitle(String device) {
    return 'Bu bölümü $device kilitledi';
  }

  @override
  String get lockRequest => 'İzin iste';

  @override
  String get lockRequested => 'İzin istendi, yanıt bekleniyor';

  @override
  String get lockRefused => 'İzin verilmedi';

  @override
  String get lockTooSoon =>
      'İzin az önce reddedildi, biraz sonra yeniden isteyin';

  @override
  String get lockByPassword => 'Ebeveyn parolasıyla aç';

  @override
  String get lockByCode => 'Kurtarma koduyla kilidi kaldır';

  @override
  String get lockCodeLabel => '12 haneli kod';

  @override
  String get lockRemoved => 'Kilit kalktı';

  @override
  String get pcAlertLock => 'Ayar kilidinde izin istenince';

  @override
  String get pcAlertLockSubtitle =>
      'Kilidi bu telefon yönetiyorsa haber verilir';

  @override
  String get auditLockPermit => 'Ayar kilidinde izin';

  @override
  String get lockOnPhone => 'Kilitli';

  @override
  String get lockBodyPhone =>
      'Bu telefondaki uzaktan kontrol ayarları ve eşleşmeler yalnız izninizle değişir.';

  @override
  String lockWaitingPhone(String device) {
    return '$device üzerinde Uzaktan Kontrol\'ü açıp onaylayın. Sonraki değişiklikler sorulmaz.';
  }

  @override
  String get lockManagedByPhone =>
      'Kilidi o cihazdan ya da telefonda kurtarma koduyla kaldırabilirsiniz.';

  @override
  String get lockPhoneLimits => 'Kilit neyi engelleyemez?';

  @override
  String get lockPhoneLimitsBody =>
      'Telefonu kullanan kişi uygulamayı kaldırabilir, verilerini silebilir ya da telefonu güvenli modda açabilir. Android bunları kapatmaya izin vermiyor.';

  @override
  String get lockPhoneLost =>
      'Telefona 24 saat ulaşılamazsa size haber veririz.';

  @override
  String lockLocalPhone(String device) {
    return '$device kilitledi, değiştirmek için izin gerekiyor';
  }

  @override
  String get lockOpen => 'Aç';

  @override
  String lockAskTitlePhone(String device) {
    return '$device bu telefonun ayarlarını kilitlemek istiyor';
  }

  @override
  String get lockAskBodyPhone =>
      'Onaylarsanız uzaktan kontrol ayarları ve eşleşmeler yalnız o cihazın izniyle değişir.';

  @override
  String get pcAlertLockPhone =>
      'Telefona 24 saat ulaşılamazsa da haber verilir';

  @override
  String get capLocked => 'Kilitli';

  @override
  String get lockFunctions => 'Ayarlarla birlikte kilitlensin';

  @override
  String get lockFunctionsHint =>
      'Seçtikleriniz kilitli cihazdaki Uzaktan Kontrol\'de açılmaz. Siz yönetmeye devam edersiniz.';

  @override
  String lockAskFunctions(String names) {
    return 'Şunlar da kilitlenir: $names';
  }

  @override
  String get voiceFunctionLocked => 'Bu işlev kilitli.';

  @override
  String get lockWholeApp => 'Uygulamanın tamamı';

  @override
  String get lockWholeAppHint =>
      'Uygulama açılınca yalnız kilit ekranı görünür';

  @override
  String get lockWholeAppNote => 'Siz yönetmeye devam edersiniz.';

  @override
  String get lockAskApp =>
      'Uygulamanın tamamı da kilitlenir, yalnız kilit ekranı görünür.';

  @override
  String get lockScreenTitle => 'Uygulama kilitli';

  @override
  String lockScreenPc(String device) {
    return '$device yönetiyor. Bilgisayarı kullanmaya devam edebilirsin.';
  }

  @override
  String lockScreenPhone(String device) {
    return '$device yönetiyor. Telefonu kullanmaya devam edebilirsin.';
  }

  @override
  String get lockRemove => 'Kilidi kaldır';

  @override
  String get lockRemoveAsk => 'Ayar kilidi kaldırılsın mı?';

  @override
  String lockLocalNote(String device, String names) {
    return '$device şu hesabı kilitledi: $names';
  }

  @override
  String lockAskTitle(String device) {
    return '$device bu bilgisayarın ayarlarını kilitlemek istiyor';
  }

  @override
  String lockAskBody(String names) {
    return 'Kilitlenecek hesap: $names. Bu hesapta uzaktan kontrol ayarları ve eşleşmeler yalnız ebeveyn parolasıyla değişir.';
  }

  @override
  String get lockFirstPassword =>
      'Önce bir ebeveyn parolası koyun. Windows yönetici parolanızdan farklı olsun.';

  @override
  String get lockNewPassword => 'Yeni ebeveyn parolası';

  @override
  String get lockPasswordShort => 'Parola 4 ile 128 karakter arasında olmalı';

  @override
  String get lockNeedsParent => 'Ayarlar kilitli, ebeveyn parolası gerekli';

  @override
  String lockElevationBody(String device) {
    return 'Bu ayarları $device kilitledi. Değiştirmek için ebeveyn parolasını girin.';
  }

  @override
  String get auditLockRemove => 'Ayar kilidini kaldırma';

  @override
  String get auditWhyLockedSettings => 'Ayarlar kilitlendi';

  @override
  String get quickKeys => 'Hızlı tuşlar';

  @override
  String get quickKeysEdit => 'Düzenle';

  @override
  String get quickKeysReset => 'Varsayılana dön';

  @override
  String get quickKeysCount => 'Kaç tuş görünsün?';

  @override
  String get quickKeysHome => 'Ana sayfada';

  @override
  String get quickKeysOthers => 'Diğerleri';

  @override
  String get quickKeysOthersHint => 'Artıya basınca son tuşun yerine geçer.';

  @override
  String quickKeyUp(String name) {
    return '$name, yukarı al';
  }

  @override
  String quickKeyDown(String name) {
    return '$name, aşağı al';
  }

  @override
  String quickKeyAdd(String name) {
    return '$name, ana sayfaya koy';
  }

  @override
  String get overviewAll => 'Bütün işlevler';

  @override
  String get overviewDetails => 'Sistem ve cihaz bilgisi';

  @override
  String get navBalance => 'Denge';

  @override
  String get filesPickDevice => 'Hangi cihazın dosyalarına bakacaksınız?';

  @override
  String get filesUnsupported => 'Bu cihazda dosyalara bakılamıyor.';

  @override
  String get balancePhone =>
      'Bu telefondaki sürümde Dijital denge yok. Orada uygulamayı güncelleyin.';

  @override
  String get balanceOld =>
      'Bu bilgisayardaki sürümde Dijital denge yok. Orada uygulamayı güncelleyin.';

  @override
  String get thisDeviceHint => 'Eşleştirme kodu ve durum';

  @override
  String get allDevices => 'Tüm cihazlar';

  @override
  String get otherDevices => 'Diğer cihazlar';

  @override
  String get openScreen => 'Ekranı aç';

  @override
  String get screenOne => 'Tek ekran';

  @override
  String screenMany(int n) {
    return '$n monitör';
  }

  @override
  String screenQualityOf(String quality) {
    return '$quality kalite';
  }

  @override
  String get overviewFiles => 'Göz at, indir, yükle';

  @override
  String get overviewKeys => 'Geri, ana ekran, kilit';

  @override
  String get overviewPower => 'Kapat, uyku, kilitle';

  @override
  String get overviewAudio => 'Ses düzeyi ve medya';

  @override
  String get deviceSection => 'Cihaz';

  @override
  String percentValue(int value) {
    return '%$value';
  }

  @override
  String get sideMenuShow => 'Yan menüyü aç, Ctrl+B';

  @override
  String get sideMenuHide => 'Yan menüyü kapat, Ctrl+B';

  @override
  String get showAll => 'Tümü';

  @override
  String diskFree(String free) {
    return '$free boş';
  }

  @override
  String get columnName => 'Ad';

  @override
  String get columnPid => 'PID';

  @override
  String sortBy(String column) {
    return '$column sütununa göre sırala';
  }

  @override
  String killNamed(String name) {
    return '$name: Sonlandır';
  }

  @override
  String get pairAction => 'Eşleştir';

  @override
  String pairNamed(String name) {
    return '$name: Eşleştir';
  }

  @override
  String openSectionOf(String name, String section) {
    return '$name: $section';
  }

  @override
  String get appGeneral => 'Genel';

  @override
  String get clientNameTitle => 'Bu kumandanın adı';

  @override
  String get clientNameSubtitle =>
      'Bağlandığınız cihazlarda bu adla görünürsünüz';

  @override
  String get startPageTitle => 'Açılış sayfası';

  @override
  String get startPageDevices => 'Cihazlar';

  @override
  String get startPageLast => 'Son cihaz';

  @override
  String get appFiles => 'Dosyalar';

  @override
  String get downloadDirTitle => 'İndirme klasörü';

  @override
  String get downloadDirDefault => 'İndirilenler';

  @override
  String get downloadDirReset => 'İndirilenler\'e kaydet';

  @override
  String get downloadDirResetAction => 'Geri al';

  @override
  String get fileSortTitle => 'Sıralama';

  @override
  String get autoReconnectTitle => 'Otomatik yeniden bağlan';

  @override
  String get discoveryTitle => 'Ağdaki cihazları bul';

  @override
  String get discoverySubtitle =>
      'Kapalıyken yalnız eklediğiniz adresler kullanılır';

  @override
  String get askMobileTitle => 'Mobil veride sor';

  @override
  String get askMobileSubtitle => 'Dosya aktarmadan önce sorar';

  @override
  String get thisPcSection => 'Bu PC';

  @override
  String get thisPhoneSection => 'Bu telefon';

  @override
  String get addressTitle => 'Adres';

  @override
  String get portTitle => 'Port';

  @override
  String get noNetwork => 'Ağ bağlantısı yok';

  @override
  String get mobileDataTitle => 'Mobil veri kullanılsın mı?';

  @override
  String get mobileDataBody => 'Aktarım mobil verinizi kullanabilir.';

  @override
  String get mobileDataUse => 'Kullan';

  @override
  String get giveUp => 'Vazgeç';

  @override
  String get transferOnMobile => 'Mobil veride bekletildi';

  @override
  String get screenOpening => 'Ekranı açarken';

  @override
  String get defaultQuality => 'Varsayılan kalite';

  @override
  String get lastFrameTitle => 'Ekran kutusunda son görüntü';

  @override
  String get lastFrameHint =>
      'Son izlediğiniz görüntü silik görünür. Uygulama kapanınca silinir.';

  @override
  String lastFrameAt(String time) {
    return 'Son görüntü · $time';
  }

  @override
  String get startFullscreenTitle => 'Tam ekran başlat';

  @override
  String get showKeysTitle => 'Kısayol tuşlarını göster';

  @override
  String get showKeysSubtitle =>
      'Ekranın altında Ctrl, Esc, F1 gibi tuşlar görünür';

  @override
  String get showStatsTitle => 'Yayın bilgisini göster';

  @override
  String get showStatsSubtitle => 'Kare hızı ve gecikme';

  @override
  String get controlSection => 'Kontrol';

  @override
  String get releaseKeyTitle => 'Klavyeyi bırakma tuşu';

  @override
  String get releaseKeySubtitle => 'Basınca klavye yeniden bu PC\'de çalışır';

  @override
  String get releaseKeyValue => 'Sağ Ctrl';

  @override
  String get touchModeTitle => 'Dokunma şekli';

  @override
  String get touchModeDirect => 'Doğrudan';

  @override
  String get touchModeTouchpad => 'Dokunmatik yüzey';

  @override
  String get deviceSettings => 'Cihaz ayarları';

  @override
  String get addressesTitle => 'Adresler';

  @override
  String addressCount(int count) {
    return '$count adres';
  }

  @override
  String get addressLastUsed => 'Son kullanılan';

  @override
  String get addressLan => 'Yerel ağ';

  @override
  String get addressVpn => 'VPN';

  @override
  String get addressOther => 'Diğer adres';

  @override
  String addressMenu(String address) {
    return '$address için seçenekler';
  }

  @override
  String get addressRename => 'Adlandır';

  @override
  String get addressCopy => 'Kopyala';

  @override
  String get addressCopied => 'Adres kopyalandı';

  @override
  String get addressDelete => 'Sil';

  @override
  String get addressNameTitle => 'Adresin adı';

  @override
  String get addressNameHint => 'Örneğin Ev ya da Tailscale';

  @override
  String get addressNew => 'Yeni adres';

  @override
  String get addressNewSubtitle => 'Bütün adresler birlikte denenir';

  @override
  String get addressAdd => 'Ekle';

  @override
  String get addressInvalid => 'Geçerli bir IP adresi ya da ad girin';

  @override
  String get addressPortHelp => 'Boş bırakılırsa 47800';

  @override
  String get forThisDevice => 'Bu cihaz için';

  @override
  String get displayNameTitle => 'Görünen ad';

  @override
  String get displayNameHint => 'Boş bırakılırsa cihazın kendi adı kullanılır';

  @override
  String get deviceQualityTitle => 'Ekran kalitesi';

  @override
  String get deviceQualityDefault => 'Varsayılan';

  @override
  String get hiddenFilesTitle => 'Gizli dosyaları göster';

  @override
  String get removeDeviceSubtitle =>
      'Yeniden kullanmak için eşleştirmeniz gerekir';

  @override
  String get pairedControllers => 'Eşleşmiş kumandalar';

  @override
  String get newController => 'Yeni kumanda';

  @override
  String revokeFor(String name) {
    return '$name: erişimi iptal et';
  }

  @override
  String get advancedPermissions => 'Gelişmiş izinler';

  @override
  String get accessSettings => 'Erişim ayarları';

  @override
  String get accessSettingsPcHint =>
      'Kumandalar, yönetici onayı, gelişmiş izinler';

  @override
  String get serviceRunning => 'Arka plan hizmeti çalışıyor';

  @override
  String pairedCount(int count) {
    return '$count eşleşmiş kumanda';
  }

  @override
  String get remoteControlSection => 'Uzaktan kontrol';

  @override
  String get aboutVersion => 'Sürüm';

  @override
  String get aboutApp => 'Uygulama';

  @override
  String get aboutService => 'Arka plan hizmeti';

  @override
  String get aboutServiceRunning => 'Çalışıyor';

  @override
  String get aboutServiceStopped => 'Çalışmıyor';

  @override
  String get aboutHelp => 'Yardım';

  @override
  String get helpTopics => 'Yardım konuları';

  @override
  String get logExport => 'Tanılama günlüğü';

  @override
  String get logExportHint => 'Dosya bu PC\'de kalır, yönetici onayı istenir';

  @override
  String get logExportAction => 'Dışa aktar';

  @override
  String get logExportUnavailable => 'Kurulu sürümde kullanılabilir';

  @override
  String logExportDone(String path) {
    return 'Günlük kaydedildi: $path';
  }

  @override
  String get logExportFailed =>
      'Günlük kaydedilemedi. Bu PC\'de başka bir klasör seçin.';

  @override
  String get showInFolder => 'Klasörde göster';

  @override
  String get aboutLegal => 'Yasal';

  @override
  String get licenses => 'Açık kaynak lisansları';

  @override
  String get helpPairing => 'Eşleştirme';

  @override
  String get helpPairing1 =>
      'Yöneteceğiniz cihazda Ayarlar → Bu cihaz sayfasını açıp \"Yeni cihaz eşleştir\"e basın.';

  @override
  String get helpPairing2 =>
      'Öteki cihazda \"Cihaz ekle\"yi seçip QR kodu tarayın ya da 6 haneli kodu girin.';

  @override
  String get helpPairing3 =>
      'İki ekrandaki kod aynıysa onaylayın. Değilse iptal edin, araya biri girmiş olabilir.';

  @override
  String get helpConnection => 'Bağlantı sorunları';

  @override
  String get helpConnection1 =>
      'Cihaz açık ve aynı ağda ya da VPN\'de olmalı. PC\'de Windows Ayarları → Ağ ve İnternet bölümünde ağ profili Özel olmalı.';

  @override
  String get helpConnection2 =>
      'Cihaz listede yoksa adresiyle ekleyin. Adresi o cihazda Ayarlar → Bağlantı bölümünde bulursunuz, port 47800\'dür.';

  @override
  String get helpConnection3 =>
      'Ev dışında Tailscale gibi bir VPN kullanın, VPN adresini Ayarlar → Cihazlar bölümünde ekleyin. Modemde port açmayın.';

  @override
  String get helpScreen => 'Ekran ve klavye';

  @override
  String get helpScreen1 =>
      'Görüntüye tıklayınca klavye karşı PC\'ye geçer. Geri almak için Sağ Ctrl\'ye, o yoksa Ctrl+Alt+Shift+K\'ye basın.';

  @override
  String get helpScreen2 =>
      'Win+L ve Ctrl+Alt+Del hep önünüzdeki PC\'de çalışır. Karşı PC için üst çubuktaki düğmeleri kullanın.';

  @override
  String get helpScreen3 =>
      'Kilit ekranında ya da yönetici penceresinde görüntü gelmiyorsa \"Yönetici olarak bağlan\"ı kullanın.';

  @override
  String get helpFiles => 'Dosyalar';

  @override
  String get helpFiles1 =>
      'Dosyaları iki yönde de aktarabilirsiniz. Hepsini Dosyalar → Aktarımlar\'da görürsünüz.';

  @override
  String get helpFiles2 =>
      'Bağlantı koparsa aktarım sonra kaldığı yerden sürer. Mobil veride önce size sorulur.';

  @override
  String get helpFiles3 =>
      'Telefondaki dosyalar için o telefonda \"Tüm dosyalara erişim\" iznini verin.';

  @override
  String get helpPermissions => 'Telefon izinleri';

  @override
  String get helpPermissions1 =>
      'Telefonu yönetmek için telefonda Ayarlar → Bu telefona erişim bölümünden uzaktan kontrolü açın.';

  @override
  String get helpPermissions2 =>
      'İzinler de aynı bölümdedir. Erişilebilirlik izni geri, ana ekran ve kilitleme tuşları içindir, ekranınızı okumaz.';

  @override
  String get helpPermissions3 =>
      'Ekran kapanınca bağlantı kopuyorsa \"Pil kısıtlamasından muaf\" iznini verin.';

  @override
  String get pickFolder => 'Klasör seçin';

  @override
  String get screenAppsHide => 'Uygulamaları gizle';

  @override
  String get overviewMessages => 'Bilgisayar başındaki kişiyle yazışma';

  @override
  String get sectionMessages => 'Mesajlar';

  @override
  String get messagesHide => 'Mesajları gizle';

  @override
  String get messagesFirst => 'Önce mesaj gönder';

  @override
  String get messagesNotifyOffer =>
      'Uygulama kapalıyken mesaj gelirse bildirim almazsınız.';

  @override
  String get messagesNotifyOn => 'Bildirimleri aç';

  @override
  String get messagesOlder => 'Daha eski mesajlar';

  @override
  String get messagesEmpty => 'Henüz mesaj yok';

  @override
  String get messagesHint => 'Mesaj yazın';

  @override
  String get messagesSend => 'Gönder';

  @override
  String get messagesWaiting => 'Gönderilmeyi bekliyor';

  @override
  String get messagesFailed => 'Gönderilemedi';

  @override
  String get messagesSent => 'Gönderildi';

  @override
  String get messagesRead => 'Okundu';

  @override
  String get messagesDiscard => 'Mesajı sil';

  @override
  String get messagesNoDevice => 'Eşleşmiş cihaz yok';

  @override
  String messagesUnread(int n) {
    return '$n okunmamış';
  }

  @override
  String get auditMessage => 'Mesaj gönderildi';

  @override
  String get sectionCall => 'Görüşme';

  @override
  String get overviewCall => 'Bilgisayar başındaki kişiyle konuşma';

  @override
  String get callHint => 'Bilgisayardaki kişi kabul edince başlar.';

  @override
  String get callReceive => 'Ses al';

  @override
  String get callReceiveHint =>
      'Bilgisayarın mikrofonu açılır, karşıyı duyarsınız';

  @override
  String get callSend => 'Ses gönder';

  @override
  String get callSendHint =>
      'Mikrofonunuz açılır, sesiniz bilgisayardan duyulur';

  @override
  String get callRequest => 'Görüşme iste';

  @override
  String get callAsking => 'Bilgisayarda kabul bekleniyor';

  @override
  String get callOpening => 'Kabul edildi, görüşme açılıyor';

  @override
  String get callConnecting => 'Bağlanıyor';

  @override
  String get callActive => 'Görüşme sürüyor';

  @override
  String get callCancel => 'Vazgeç';

  @override
  String get callEnd => 'Görüşmeyi bitir';

  @override
  String get callStopReceive => 'Bilgisayarın mikrofonunu kapat';

  @override
  String get callStopSend => 'Mikrofonumu kapat';

  @override
  String get callPcStopMic => 'Mikrofonu kapat';

  @override
  String get callPcStopSound => 'Karşının sesini kapat';

  @override
  String callPcMicOn(String name) {
    return 'Mikrofonunuz açık, $name sizi duyuyor';
  }

  @override
  String get callPcMicOff => 'Mikrofonunuz kapalı';

  @override
  String callPcSoundOn(String name) {
    return '$name adlı cihazın sesini duyuyorsunuz';
  }

  @override
  String callPcTitle(String name) {
    return '$name ile görüşme';
  }

  @override
  String callOther(String name) {
    return '$name ile görüşme sürüyor';
  }

  @override
  String get callEndRejected => 'Bilgisayarda kabul edilmedi';

  @override
  String get callEndTimeout => 'Bilgisayarda yanıt verilmedi';

  @override
  String get callEndLocked =>
      'Bilgisayarın ekranı kilitli olduğu için görüşme yapılamadı';

  @override
  String get callEndUser => 'Görüşme bilgisayarda bitirildi';

  @override
  String get callEndAdmin => 'Görüşme bitti';

  @override
  String get callEndIndicator =>
      'Bilgisayarda görüşme uyarısı gösterilemediği için görüşme başlamadı';

  @override
  String get callEndIndicatorLost =>
      'Bilgisayardaki görüşme uyarısı kapandığı için görüşme bitti';

  @override
  String get callEndNoApp =>
      'Bilgisayarda Uzaktan Kontrol uygulaması açılamadı';

  @override
  String get callEndAppClosed =>
      'Bilgisayardaki uygulama kapandığı için görüşme bitti';

  @override
  String get callEndMedia =>
      'Mikrofon ya da kamera açılamadı. Takılı olduğuna ve izin verildiğine bakın.';

  @override
  String get callEndConnect =>
      'Bağlantı kurulamadı. İki cihazın aynı ağda olduğuna bakın.';

  @override
  String get callEndConnection => 'Bağlantı koptuğu için görüşme bitti';

  @override
  String get callEndAdminMode => 'Yönetici Modu kapandığı için görüşme bitti';

  @override
  String get callEndOther => 'Görüşme bitti';

  @override
  String get callMicDenied =>
      'Ses göndermek için telefonda mikrofon izni verin';

  @override
  String callCooldown(int n) {
    return '$n saniye sonra yeniden isteyebilirsiniz.';
  }

  @override
  String get auditCallRequest => 'Görüşme istendi';

  @override
  String get auditCallAccept => 'Görüşme bilgisayarda kabul edildi';

  @override
  String get auditCallClose => 'Görüşmede ortam kapatıldı';

  @override
  String get auditCallEnd => 'Görüşme bitti';

  @override
  String get callVideoReceiveHint =>
      'Bilgisayarın kamerası açılır, karşıyı görürsünüz';

  @override
  String get callVideoReceive => 'Görüntü al';

  @override
  String get callVideoSend => 'Görüntü gönder';

  @override
  String get callVideoSendHint => 'Kameranız açılır, bilgisayarda görünürsünüz';

  @override
  String get callStopSee => 'Bilgisayarın kamerasını kapat';

  @override
  String get callStopShow => 'Kameramı kapat';

  @override
  String get callPcStopCam => 'Kamerayı kapat';

  @override
  String get callPcStopVideo => 'Karşının görüntüsünü kapat';

  @override
  String callPcCamOn(String name) {
    return 'Kameranız açık, $name sizi görüyor';
  }

  @override
  String get callFlip => 'Ön / arka kamera';

  @override
  String get callPickCamera => 'Kamera seç';

  @override
  String get callOwnVideo => 'Kendi kameranız';

  @override
  String callOtherVideo(String name) {
    return '$name kamerası';
  }

  @override
  String get callVideoWaiting => 'Görüntü bekleniyor';

  @override
  String callDeclined(String media) {
    return 'Bilgisayarda kabul edilmedi: $media';
  }

  @override
  String callAddingSoon(int n, String media) {
    return '$n saniye sonra açılacak: $media';
  }

  @override
  String get auditCallAddDirect => 'Görüşmeye sorulmadan eklendi';

  @override
  String callAdding(String media) {
    return 'Bilgisayarda kabul bekleniyor: $media';
  }

  @override
  String get callOpenPanel => 'Görüşme seçenekleri';

  @override
  String get callHidePanel => 'Görüşme seçeneklerini gizle';

  @override
  String get auditCallAdd => 'Görüşmeye ortam ekleme isteği';

  @override
  String callFailed(String media) {
    return '$media açılamadı. Bağlı olduğuna ve başka bir uygulamada kullanılmadığına bakın.';
  }

  @override
  String get callCameraDenied =>
      'Görüntü göndermek için telefonda kamera izni verin';

  @override
  String get callCameraBusy =>
      'Kameranız şu an bilgisayara görüntü gönderiyor. Önce \"Telefonu kamera yap\"ı durdurun.';

  @override
  String get callCameraFailed => 'Kamera değiştirilemedi';

  @override
  String get cameraInCall =>
      'Kameranız görüşmede kullanılıyor. Önce görüşmeyi bitirin.';

  @override
  String get sectionApps => 'Uygulamalar';

  @override
  String get searchApps => 'Uygulama veya pencere ara';

  @override
  String get openWindowsHeader => 'Açık';

  @override
  String get pinnedAppsHeader => 'Sabitlenenler';

  @override
  String get allAppsHeader => 'Tüm uygulamalar';

  @override
  String get appsScanning => 'PC\'deki uygulamalar taranıyor…';

  @override
  String get noApps => 'Uygulama bulunamadı';

  @override
  String get noMatchingApp => 'Eşleşen uygulama ya da pencere yok';

  @override
  String get noOpenWindows => 'Açık pencere yok';

  @override
  String get windowActive => 'Önde';

  @override
  String get windowMinimized => 'Simge durumunda';

  @override
  String launchApp(String name) {
    return '$name uygulamasını aç';
  }

  @override
  String appLaunching(String name) {
    return '$name açılıyor';
  }

  @override
  String switchToWindow(String title) {
    return '$title penceresine geç';
  }

  @override
  String windowActivated(String title) {
    return '$title öne getirildi';
  }

  @override
  String closeWindow(String title) {
    return '$title penceresini kapat';
  }

  @override
  String windowStillOpen(String title) {
    return '$title hâlâ açık, PC\'de bir soru bekliyor olabilir';
  }

  @override
  String pinApp(String name) {
    return '$name uygulamasını sabitle';
  }

  @override
  String unpinApp(String name) {
    return '$name sabitlemesini kaldır';
  }

  @override
  String pinLimit(int count) {
    return 'En çok $count uygulama sabitlenebilir';
  }

  @override
  String get overviewApps => 'Aç, pencerelere geç, işlemleri gör';

  @override
  String overviewWindows(int count) {
    return '$count açık';
  }

  @override
  String windowGone(String title) {
    return '$title artık açık değil';
  }

  @override
  String appGone(String name) {
    return '$name artık PC\'de yok, liste yenileniyor';
  }

  @override
  String get clipboardTitle => 'Pano';

  @override
  String clipboardAuto(String device) {
    return 'Panoyu eşitle: $device';
  }

  @override
  String get clipboardHintPhone =>
      'Bilgisayarda kopyaladığınız metin bu telefona gelir. Telefondaki metin, uygulama açıkken bilgisayara gider.';

  @override
  String get clipboardHintPc =>
      'Bir cihazda kopyaladığınız metin öbürüne de kopyalanır.';

  @override
  String get clipboardHintToPhone =>
      'Bu PC\'de kopyaladığınız metin telefona da gider.';

  @override
  String get clipboardAutoOff => 'Bu cihazla kapalı';

  @override
  String clipboardLastSent(String time, String device) {
    return 'Son: $time · $device cihazına gönderildi';
  }

  @override
  String clipboardLastReceived(String time, String device) {
    return 'Son: $time · $device cihazından alındı';
  }

  @override
  String clipboardLastSensitive(String time) {
    return 'Son: $time · Gizli metin gönderilmedi';
  }

  @override
  String clipboardLastTooLarge(String time) {
    return 'Son: $time · Metin çok uzun olduğu için gönderilmedi';
  }

  @override
  String clipboardLastFailed(String time) {
    return 'Son: $time · Aktarılamadı';
  }

  @override
  String get startWithWindowsNeedsMirror =>
      'Önce bir telefonla pano eşitlemeyi ya da bildirimleri açın';

  @override
  String get padDriverMissingHint =>
      'Bilgisayarda Ayarlar → Bu PC\'ye erişim bölümünden sürücüyü kurun. Bilgisayarı yeniden başlatıp yeniden denetleyin.';

  @override
  String get padSetupGroup => 'Oyun kolu';

  @override
  String get padSetupTitle => 'Oyun kolu sürücüsü';

  @override
  String get padSetupHint =>
      'Telefonu oyun kolu olarak kullanmak için gerekir.';

  @override
  String get padSetupInstalled => 'Kurulu';

  @override
  String get padSetupRestart =>
      'Kuruldu. Kullanmak için bilgisayarı yeniden başlatın.';

  @override
  String get padSetupAction => 'Kur';

  @override
  String get padSetupRetry => 'Yeniden dene';

  @override
  String get padSetupWaiting => 'Windows yönetici onayı bekleniyor…';

  @override
  String padSetupDownloading(int percent) {
    return 'İndiriliyor: %$percent';
  }

  @override
  String get padSetupInstalling =>
      'Kuruluyor… Klavye ve fare kısa süre kopabilir.';

  @override
  String get padSetupConfirmTitle => 'Oyun kolu sürücüsü kurulsun mu?';

  @override
  String get padSetupConfirmBody =>
      'İki program resmî sayfalarından indirilip kurulur:\n\n• usbip-win2 0.9.8.1, BSD-2-Clause\n• VIIPER 0.10.1, GPL-3.0\n\nAçık dosyalarınızı önce kaydedin. Klavye, fare ve disk kısa süre kopabilir, sonunda bilgisayarı yeniden başlatmanız gerekir.\n\nSürücü nadiren mavi ekrana yol açabilir. Önce bir geri yükleme noktası oluşturun.';

  @override
  String get padSetupCancelled =>
      'Yönetici onayı verilmedi, hiçbir şey kurulmadı.';

  @override
  String get padSetupOffline =>
      'İndirilemedi. İnternet bağlantınıza bakıp yeniden deneyin.';

  @override
  String get padSetupUntrusted =>
      'İndirilen dosya güvenlik kontrolünden geçmedi, kurulmadı.';

  @override
  String get padSetupInstallerFailed =>
      'Sürücü kurulamadı. Bilgisayarı yeniden başlatıp yeniden deneyin.';

  @override
  String get padSetupBusy =>
      'Başka bir sürücü kurulumu sürüyor. Bitince yeniden deneyin.';

  @override
  String get padSetupFailed => 'Sürücü kurulamadı.';

  @override
  String get sendTextTitle => 'Bilgisayara gönder';

  @override
  String get sendTextPick => 'Metin hangi bilgisayara gitsin?';

  @override
  String sendTextSending(String device) {
    return '$device bilgisayarına gönderiliyor…';
  }

  @override
  String sendTextSent(String device) {
    return '$device panosuna kopyalandı';
  }

  @override
  String get sendTextNoPc =>
      'Eşleşmiş bilgisayar yok. Önce bilgisayarınızı eşleştirin.';

  @override
  String get sendTextEmpty => 'Gönderilecek metin yok.';

  @override
  String get sendTextTooLarge => 'Metin çok uzun.';

  @override
  String get sendTextOther => 'Başka bilgisayar';

  @override
  String get sendTextOldAgent =>
      'Bilgisayardaki uygulama eski. Güncelleyip yeniden deneyin.';

  @override
  String get clipboardRemoteOff => 'Karşı cihazda Pano paylaşımı kapalı';

  @override
  String get allowClipboard => 'Pano paylaşımı';

  @override
  String get allowClipboardHint =>
      'Eşleşmiş cihazlar bu PC\'de kopyaladığınız metni alabilir, buraya metin gönderebilir';

  @override
  String get allowClipboardPhoneHint =>
      'Eşleşmiş cihazlar bu telefonun panosuna metin yazabilir';

  @override
  String get sectionNotifications => 'Bildirimler';

  @override
  String get overviewNotifications => 'Telefondaki bildirimler';

  @override
  String get mirrorSwitch => 'Bildirimleri bu PC\'de göster';

  @override
  String get mirrorSwitchHint => 'Telefonun bildirimleri burada da çıkar';

  @override
  String get mirrorOffHint => 'Kapalıyken telefondan hiçbir bildirim alınmaz.';

  @override
  String get noNotifications => 'Telefonda açık bildirim yok';

  @override
  String get notificationsNoPermission =>
      'Telefonda bildirim paylaşımı kapalı. Telefonda Ayarlar → Bu telefona erişim bölümünden açın.';

  @override
  String get notificationsUnsupported =>
      'Telefondaki uygulama bunu desteklemiyor. Uygulamayı güncelleyin.';

  @override
  String dismissNotification(String title) {
    return 'Kapat: $title';
  }

  @override
  String get notificationNotClearable => 'Bu bildirim uzaktan kapatılamaz';

  @override
  String newNotifications(int count) {
    return '$count yeni bildirim';
  }

  @override
  String newNotificationFrom(String device) {
    return 'Yeni bildirim · $device';
  }

  @override
  String get notificationSettings => 'Bildirimler';

  @override
  String get hideNotificationContent => 'Uyarıda içeriği gizle';

  @override
  String get hideNotificationContentHint =>
      'Windows uyarısında yalnız uygulama adı görünür';

  @override
  String get startWithWindows => 'Windows açılınca başlat';

  @override
  String get startWithWindowsHint => 'Pencere açılmadan, saatin yanında başlar';

  @override
  String get allowNotifications => 'Bildirim paylaşımı';

  @override
  String get allowNotificationsHint =>
      'Eşleşmiş bilgisayarlar bu telefonun bildirimlerini görür ve kapatabilir. Mesaj ve banka bildirimleri de görünür.';

  @override
  String get notificationAccessNeeded => 'Android bildirim erişimi gerekli';

  @override
  String get notificationAccessNeededHint =>
      'Açılan ekranda Uzaktan Kontrol\'e izin verin. \"Kısıtlanmış ayar\" yazarsa uygulama bilgisinde üç noktadan kısıtlı ayarlara izin verin.';

  @override
  String get notificationAppsTitle => 'Bildirimi gönderilen uygulamalar';

  @override
  String get sectionGamepad => 'Oyun kolu';

  @override
  String get overviewGamepad => 'Telefonu kol olarak kullan';

  @override
  String get padOpen => 'Kolu aç';

  @override
  String get padDriverReady => 'Kol sürücüsü hazır';

  @override
  String get padDriverMissing => 'PC\'de kol sürücüsü kurulu değil';

  @override
  String get padDriverError => 'Kol sürücüsü çalışmadı';

  @override
  String get padDriverErrorHint =>
      'PC\'yi yeniden başlatıp yeniden deneyin. Düzelmezse sürücüyü kaldırıp yeniden kurun.';

  @override
  String get padDriverExposed =>
      'VIIPER ağdaki başka cihazlara açık çalışıyor. PC\'de VIIPER\'ı kapatın, gerekince kendiliğinden açılır.';

  @override
  String get padDriverNoSession =>
      'PC\'de oturum açık değil. Oturum açıp yeniden deneyin.';

  @override
  String get padUnsupported =>
      'Bu PC\'deki sürüm oyun kolunu desteklemiyor. PC\'yi güncelleyin.';

  @override
  String padLimit(int max) {
    return 'PC\'ye en çok $max kol bağlanır. Başka bir telefondaki kolu kapatın.';
  }

  @override
  String get padCheckAgain => 'Yeniden denetle';

  @override
  String get padProfiles => 'Hazır düzenler';

  @override
  String get padMine => 'Benim düzenlerim';

  @override
  String get padMineEmpty =>
      'Hazır bir düzeni kopyalayıp düğmeleri istediğiniz gibi yerleştirin.';

  @override
  String get padCopy => 'Seçili düzeni kopyala';

  @override
  String get padCopyTitle => 'Yeni düzen';

  @override
  String get padCopyHint => 'Oyunun adını yazabilirsiniz.';

  @override
  String get padEdit => 'Düzenle';

  @override
  String get padDelete => 'Sil';

  @override
  String padDeleteTitle(String name) {
    return '$name silinsin mi?';
  }

  @override
  String get padDeleteBody => 'Düzen bu telefondan silinir.';

  @override
  String padMore(String name) {
    return '$name seçenekleri';
  }

  @override
  String get padGeneral => 'Genel';

  @override
  String get padGeneralHint => 'Bütün düğmeler';

  @override
  String get padRace => 'Yarış';

  @override
  String get padRaceHint => 'Telefonu direksiyon gibi eğin';

  @override
  String get padShooter => 'Nişancı';

  @override
  String get padShooterHint => 'LT basılıyken telefonu çevirerek nişan alın';

  @override
  String get padFlight => 'Uçuş';

  @override
  String get padFlightHint =>
      'Eğerek yönlendirin, gaz kolu bıraktığınız yerde kalır';

  @override
  String get padFight => 'Dövüş / klasik';

  @override
  String get padFightHint => 'Büyük yön tuşları ve altı büyük düğme';

  @override
  String get padVibration => 'Titreşim';

  @override
  String get padOnlineWarning =>
      'Bazı çevrim içi oyunlar sanal kolu hile sayıp hesabınızı kapatabilir. Emin değilseniz çevrim içi oyunlarda kullanmayın.';

  @override
  String get padConnecting => 'Bağlanıyor…';

  @override
  String get padInterrupted => 'Bağlantı koptu, yeniden deneniyor…';

  @override
  String padPlayer(int n) {
    return '$n. oyuncu';
  }

  @override
  String get padConnected => 'Bağlı';

  @override
  String get padStoppedPaused =>
      'Uygulama arka plana geçtiği için kol kapatıldı.';

  @override
  String get padStoppedReplaced =>
      'Kol bu telefonda yeniden açıldığı için kapandı.';

  @override
  String get padStoppedIce =>
      'PC ile bağlantı kurulamadı. Telefon ve PC aynı ağda mı?';

  @override
  String get padStoppedDriver => 'Kol sürücüsü PC\'de durdu.';

  @override
  String get padStopped => 'Kol kapandı.';

  @override
  String get padMenu => 'Kol menüsü';

  @override
  String get padResume => 'Oyuna dön';

  @override
  String get padClose => 'Kolu kapat';

  @override
  String get padCenter => 'Ortala';

  @override
  String get padNoMotion =>
      'Bu telefonda hareket algılayıcısı yok. Dokunmatik çubuğu kullanın.';

  @override
  String get padStickLeft => 'Sol çubuk';

  @override
  String get padStickRight => 'Sağ çubuk';

  @override
  String get padDpad => 'Yön tuşları';

  @override
  String get padGas => 'Gaz';

  @override
  String get padBrake => 'Fren';

  @override
  String get padThrottle => 'Gaz kolu';

  @override
  String get padGuide => 'Ana düğme';

  @override
  String get padButtonL3 => 'L3, sol çubuğa basma';

  @override
  String get padButtonR3 => 'R3, sağ çubuğa basma';

  @override
  String get padEditorPart => 'Düzenlenen parça';

  @override
  String padHiddenPart(String name) {
    return '$name, gizli';
  }

  @override
  String get padSmaller => 'Küçült';

  @override
  String get padLarger => 'Büyüt';

  @override
  String get padLeft => 'Sola taşı';

  @override
  String get padRight => 'Sağa taşı';

  @override
  String get padUp => 'Yukarı taşı';

  @override
  String get padDown => 'Aşağı taşı';

  @override
  String get padHide => 'Gizle';

  @override
  String get padShow => 'Göster';

  @override
  String get padUndo => 'Geri al';

  @override
  String get padReset => 'İlk hâline döndür';

  @override
  String get padSettings => 'Düzen ayarları';

  @override
  String get padSaved => 'Düzen kaydedildi.';

  @override
  String get padDiscardTitle => 'Değişiklikler kaydedilmedi';

  @override
  String get padDiscardBody => 'Çıkarsanız yaptığınız değişiklikler silinir.';

  @override
  String get padDiscard => 'Kaydetmeden çık';

  @override
  String get padOpacity => 'Saydamlık';

  @override
  String get padStickSens => 'Çubuk hassasiyeti';

  @override
  String get padTiltMax => 'En büyük eğim';

  @override
  String padDegrees(int n) {
    return '$n°';
  }

  @override
  String get padGyroSensX => 'Yatay nişan hassasiyeti';

  @override
  String get padGyroSensY => 'Dikey nişan hassasiyeti';

  @override
  String get padGyroAlways => 'Nişan her zaman açık';

  @override
  String get padGyroAlwaysHint =>
      'Kapalıyken nişan yalnız LT\'ye basınca çalışır';

  @override
  String get padInvertY => 'Dikey ekseni ters çevir';

  @override
  String get padDone => 'Tamam';

  @override
  String get btTitle => 'Bluetooth ile kumanda';

  @override
  String get btAddEntry => 'Yalnız Bluetooth ile ekle';

  @override
  String get btAddEntryHint =>
      'Fare, klavye ve oyun kolu çalışır, bilgisayara kurulum gerekmez';

  @override
  String get btOnlySection => 'Yalnız Bluetooth\'la eşli bilgisayarlar';

  @override
  String get btOnlyHint => 'Bluetooth · fare, klavye ve oyun kolu';

  @override
  String get btFallback => 'Bluetooth ile kullanın';

  @override
  String get btFallbackHint =>
      'Bilgisayar yakındaysa fare, klavye ve oyun kolu Wi-Fi olmadan da çalışır.';

  @override
  String get useBluetooth => 'Bluetooth ile kullan';

  @override
  String get sectionInput => 'Fare ve klavye';

  @override
  String get overviewInput => 'Dokunmatik yüzey ve yazı';

  @override
  String get inputBlocked =>
      'Windows bunu kabul etmedi. Kilit ekranında ve yönetici sorusunda çalışmaz.';

  @override
  String get inputNotWorking => 'Çalışmıyor mu?';

  @override
  String get inputNetHint =>
      'Kilit ekranında ve yönetici pencerelerinde çalışmaz. Oralar için telefonu Bluetooth\'tan bağlayın.';

  @override
  String get btStarting => 'Bluetooth hazırlanıyor…';

  @override
  String get btUnsupported => 'Bu telefon Bluetooth klavye olamıyor';

  @override
  String get btUnsupportedHint =>
      'Bu özelliği telefonun üreticisi kapatmış. Bilgisayarı Wi-Fi üzerinden yönetebilirsiniz.';

  @override
  String get btPermission => 'Bluetooth izni gerekli';

  @override
  String get btPermissionHint =>
      'Bilgisayara bağlanmak için “Yakındaki cihazlar” iznini verin. Konumunuz istenmez.';

  @override
  String get btPermissionButton => 'İzin ver';

  @override
  String get btOff => 'Bluetooth kapalı';

  @override
  String get btOffHint => 'Bu sayfa için telefonun Bluetooth\'unu açın.';

  @override
  String get btOffButton => 'Bluetooth\'u aç';

  @override
  String get btFailed => 'Bluetooth klavye açılamadı';

  @override
  String get btFailedHint =>
      'Telefonu klavye olarak kullanan başka bir uygulama varsa kapatıp yeniden deneyin.';

  @override
  String btConnecting(String name) {
    return '$name bağlanıyor…';
  }

  @override
  String btConnected(String name) {
    return 'Bağlı: $name';
  }

  @override
  String get btDisconnect => 'Bağlantıyı kes';

  @override
  String btConnectLast(String name) {
    return '$name bilgisayarına bağlan';
  }

  @override
  String get btConnectFailed => 'Bağlanılamadı';

  @override
  String get btConnectFailedHint =>
      'Bilgisayar açık ve yakında, Bluetooth\'u açık olmalı. Olmazsa aşağıdaki adımlarla yeniden ekleyin.';

  @override
  String get btRefused => 'Bilgisayar telefonu klavye olarak tanımıyor';

  @override
  String get btRefusedHint =>
      'Bilgisayar bağlantıyı kabul etmedi. Eşlemeyi iki tarafta da silip aşağıdaki adımlarla yeniden ekleyin.';

  @override
  String get btLost => 'Bağlantı koptu';

  @override
  String get btLostHint =>
      'Bilgisayar uzaklaşmış, uyumuş ya da kapanmış olabilir.';

  @override
  String btPending(String name) {
    return '$name bağlandı';
  }

  @override
  String get btPendingHint => 'Tuşlar ve fare bu cihaza gitsin mi?';

  @override
  String get btPendingYes => 'Evet, kullan';

  @override
  String get btPendingNo => 'Hayır, bağlantıyı kes';

  @override
  String get btComputers => 'Eşlenmiş bilgisayarlar';

  @override
  String get btOthers => 'Diğer eşlenmiş cihazlar';

  @override
  String get btShowOthers => 'Diğer eşlenmiş cihazları göster';

  @override
  String get btNoComputers =>
      'Telefonla eşlenmiş bilgisayar yok. Aşağıdaki adımlarla ekleyin.';

  @override
  String get btUnnamed => 'Adsız cihaz';

  @override
  String get btAdd => 'Bilgisayar ekle';

  @override
  String get btAddOld => 'Eşleme bitene kadar bu sayfayı kapatmayın.';

  @override
  String get btAdd1 =>
      '1. Bilgisayar daha önce eşlendiyse eşlemeyi iki tarafta da silin.';

  @override
  String get btAdd2 => '2. Telefonu görünür yapın ve bu sayfada kalın.';

  @override
  String get btAdd3 =>
      '3. Windows\'ta Ayarlar → Bluetooth ve cihazlar → Cihaz ekle → Bluetooth\'u açıp bu telefonu seçin.';

  @override
  String get btAdd4 => '4. İki ekrandaki kod aynıysa iki tarafta da onaylayın.';

  @override
  String get btDiscoverable => 'Telefonu görünür yap';

  @override
  String get btSettings => 'Bluetooth ayarları';

  @override
  String get btSafety =>
      'Uygulamadaki izinler burada geçmez. Erişimi kaldırmak için telefonu Windows\'un Bluetooth cihazlarından silin.';

  @override
  String get btMouse => 'Fare';

  @override
  String get btKeyboard => 'Klavye';

  @override
  String get btPad => 'Kol';

  @override
  String get btTouchpad => 'Dokunmatik yüzey';

  @override
  String get btTouchpadHint =>
      'Dokunma: sol tık\nİki parmakla dokunma: sağ tık\nİki parmakla sürükleme: kaydırma';

  @override
  String get btLeft => 'Sol tık';

  @override
  String get btRight => 'Sağ tık';

  @override
  String get btTypeLabel => 'Yazmak için dokunun';

  @override
  String get btTypeHint =>
      'Yazdıklarınız hemen bilgisayara gider, burada görünmez.';

  @override
  String btMissing(String chars) {
    return 'Bu klavye düzeninde yazılamadı: $chars';
  }

  @override
  String get btBackspace => 'Sil';

  @override
  String get btEnter => 'Enter';

  @override
  String get btLayout => 'Bilgisayarın klavye düzeni';

  @override
  String get btLayoutHint =>
      'Windows\'taki düzenle aynı olsun, yoksa yanlış harf çıkar.';

  @override
  String get btLayoutTr => 'Türkçe Q';

  @override
  String get btLayoutUs => 'İngilizce (ABD)';

  @override
  String get btPadHint =>
      'Oyun bu kolu görmezse Steam\'de Steam Input\'u açın. Titreşim için Wi-Fi kolunu kullanın.';

  @override
  String get btPadStopped => 'Bluetooth bağlantısı koptu.';

  @override
  String get viewerBlocked =>
      'Program dosyaları burada açılmaz. İndirebilirsiniz.';

  @override
  String get viewerLoading => 'Dosya açılıyor…';

  @override
  String viewerStreaming(String progress) {
    return 'Arka planda iniyor, $progress';
  }

  @override
  String get viewerUnsaved => 'Yer az olduğu için kaydedilmeden oynatılıyor';

  @override
  String get viewerNoApp => 'Bu cihazda dosyayı açacak uygulama bulunamadı.';

  @override
  String get viewerPlay => 'Oynat';

  @override
  String get viewerPause => 'Duraklat';

  @override
  String get sectionShortcuts => 'Kısayollar';

  @override
  String get overviewShortcuts => 'Tek dokunuşla uygulama, medya, kilit';

  @override
  String get shortcutMute => 'Sesi aç/kapat';

  @override
  String get shortcutVolumeDown => 'Sesi azalt';

  @override
  String get shortcutVolumeUp => 'Sesi artır';

  @override
  String get shortcutAdd => 'Ekle';

  @override
  String get shortcutEdit => 'Düzenle';

  @override
  String get shortcutDone => 'Bitti';

  @override
  String get shortcutReset => 'Hazır düzene dön';

  @override
  String get shortcutRemove => 'Kaldır';

  @override
  String get shortcutsEmpty => 'Kısayol yok. Düzenle ile ekleyin.';

  @override
  String get shortcutKindAction => 'Eylem';

  @override
  String get shortcutKindApp => 'Uygulama';

  @override
  String get shortcutKindKeys => 'Tuşlar';

  @override
  String get shortcutKey => 'Tuş';

  @override
  String get shortcutName => 'Ad';

  @override
  String get shortcutKeysNote =>
      'Tuşlar bilgisayarda öndeki pencereye gider. Yönetici pencerelerinde çalışmaz.';

  @override
  String get shortcutPageAdd => 'Sayfa ekle';

  @override
  String get shortcutPageRename => 'Sayfayı adlandır';

  @override
  String get shortcutPageRemove => 'Sayfayı kaldır';

  @override
  String shortcutPageRemoveTitle(String name) {
    return '“$name” sayfası ve düğmeleri kaldırılsın mı?';
  }

  @override
  String shortcutPageNumber(int n) {
    return 'Sayfa $n';
  }

  @override
  String shortcutIcon(int n) {
    return 'Simge $n';
  }

  @override
  String get pcAudioTitle => 'Bilgisayarın sesi';

  @override
  String get pcAudioHint => 'Bilgisayarda çalan sesi bu telefondan dinleyin';

  @override
  String get pcAudioConnecting =>
      'Bağlanıyor… Bilgisayarda izin sorulursa orada onaylayın';

  @override
  String get pcAudioPlaying => 'Bu telefonda çalıyor';

  @override
  String get pcAudioReconnecting => 'Bağlantı koptu, yeniden deneniyor…';

  @override
  String get pcAudioDenied => 'Bilgisayarda izin verilmedi';

  @override
  String get pcAudioBusy => 'Bilgisayarın sesi en çok üç cihazda dinlenebilir';

  @override
  String get pcAudioNoSession => 'Bilgisayarda açık oturum yok';

  @override
  String get pcAudioFailed => 'Bilgisayarın sesi alınamadı';

  @override
  String get allowAudio => 'Sesi sormadan dinleme';

  @override
  String get allowDirectCall => 'Sormadan görüşme';

  @override
  String get allowDirectCallHint =>
      'Yönetici Modu açıkken istenen görüşme 5 saniye sonra kendiliğinden başlar. Ekranın üstünde görüşme uyarısı ve Bitir düğmesi görünür.';

  @override
  String get callStart => 'Görüşmeyi başlat';

  @override
  String get callStartHint =>
      'Sorulmadan başlar. Bilgisayarda görüşme uyarısı görünür.';

  @override
  String callStarting(int n) {
    return '$n saniye sonra başlıyor';
  }

  @override
  String get auditCallDirect => 'Görüşme sorulmadan başladı';

  @override
  String get allowAudioHint =>
      'Kapalıyken biri bu PC\'nin sesini dinlemek isterse size sorulur';

  @override
  String get pcAudioDelay => 'Gecikme';

  @override
  String get pcAudioDelayHint =>
      'Ses kesiliyorsa Kesintisiz\'i, video izliyorsanız Az\'ı seçin';

  @override
  String get pcAudioDelayLow => 'Az';

  @override
  String get pcAudioDelayBalanced => 'Dengeli';

  @override
  String get pcAudioDelaySmooth => 'Kesintisiz';

  @override
  String get pcAudioLow => 'Az veri kullan';

  @override
  String get pcAudioLowHint =>
      'Ses kalitesi düşer, saatte 700 yerine 170 MB harcar';

  @override
  String get sectionPresentation => 'Sunum';

  @override
  String get overviewPresentation => 'Slayt geçişi, süre sayacı';

  @override
  String get presentationStart => 'Baştan başlat';

  @override
  String get presentationStartHere => 'Buradan başlat';

  @override
  String get presentationBlack => 'Ekranı karart';

  @override
  String get presentationEnd => 'Bitir';

  @override
  String get presentationPrevious => 'Önceki';

  @override
  String get presentationNext => 'Sonraki';

  @override
  String get timerStart => 'Sayacı başlat';

  @override
  String get timerPause => 'Sayacı duraklat';

  @override
  String get timerReset => 'Sayacı sıfırla';

  @override
  String get timerPlan => 'Planlanan süre';

  @override
  String get timerNoPlan => 'Süre sınırı yok';

  @override
  String timerMinutes(int n) {
    return '$n dakika';
  }

  @override
  String timerLeft(String time) {
    return 'Kalan $time';
  }

  @override
  String timerOver(String time) {
    return 'Süre $time aşıldı';
  }

  @override
  String get pointerPad => 'İşaretçi: basılı tutup sürükleyin';

  @override
  String get sectionPhotoBackup => 'Fotoğraf yedeği';

  @override
  String get overviewPhotoBackup => 'Fotoğrafları bilgisayara kopyala';

  @override
  String get folderPickTitle => 'Klasör seçin';

  @override
  String get folderPickThis => 'Bu klasörü seç';

  @override
  String get folderEmpty => 'İçinde klasör yok';

  @override
  String get change => 'Değiştir';

  @override
  String get backupPermission =>
      'Yedeklemek için fotoğraflara izin verin. Telefondaki fotoğraflar değişmez ve silinmez.';

  @override
  String get backupAllow => 'İzin ver';

  @override
  String get backupNoAccess =>
      'Fotoğraflara izin verilmedi. Telefonun ayarlarından izin verebilirsiniz.';

  @override
  String get backupReadFailed => 'Fotoğraflar okunamadı';

  @override
  String get backupAllDone => 'Hepsi yedeklendi';

  @override
  String backupMissing(int n) {
    return '$n dosya yedeklenmedi';
  }

  @override
  String backupTotal(int n) {
    return 'Telefonda $n fotoğraf var';
  }

  @override
  String backupFolder(String path) {
    return 'Bilgisayardaki klasör: $path';
  }

  @override
  String get backupStartAll => 'Yedeklenmeyenleri yedekle';

  @override
  String backupStartSelected(int n) {
    return 'Seçilen $n dosyayı yedekle';
  }

  @override
  String get backupStop => 'Durdur';

  @override
  String backupRunning(int done, int total) {
    return '$done / $total yedeklendi';
  }

  @override
  String backupDone(int n) {
    return '$n dosya yedeklendi';
  }

  @override
  String backupPartly(int done, int failed) {
    return '$done dosya yedeklendi, $failed dosya yedeklenemedi';
  }

  @override
  String backupCancelled(int n) {
    return 'Durduruldu, $n dosya yedeklendi';
  }

  @override
  String backupNoConnection(int n) {
    return 'Bilgisayara ulaşılamadı. $n dosya yedeklendi, kalanı sonra yedeklenir.';
  }

  @override
  String get backupUnpaired =>
      'Bilgisayar eşleştirmeyi kaldırmış. Yeniden eşleştirin.';

  @override
  String get backupBadFolder =>
      'Bu klasöre yazılamıyor. Başka bir klasör seçin.';

  @override
  String photoBackedUp(String name) {
    return '$name, yedeklendi';
  }

  @override
  String get autoBackupTitle => 'Ev ağında kendiliğinden yedekle';

  @override
  String get autoBackupSubtitle =>
      'Bu Wi-Fi\'dayken yeni fotoğraflar bilgisayara kopyalanır';

  @override
  String get autoBackupAllFolders => 'Diğer klasörler de';

  @override
  String get autoBackupAllFoldersSubtitle =>
      'Ekran görüntüleri ve indirilen fotoğraflar da yedeklenir';

  @override
  String get autoBackupAccess =>
      'Kendiliğinden yedek için bütün fotoğraflara izin verin';

  @override
  String get autoBackupWifi => 'Önce evinizdeki Wi-Fi’a bağlanın';

  @override
  String get autoBackupAway => 'Bilgisayar bu ağda değil. Evdeyken açın.';

  @override
  String autoBackupLast(String when, int n) {
    return 'Son yedek $when: $n dosya';
  }

  @override
  String autoBackupUnfinished(String when) {
    return '$when tarihindeki yedek bitmedi, kalanı sonra sürer';
  }

  @override
  String backupTotalVideos(int n) {
    return 'Telefonda $n fotoğraf ve video var';
  }

  @override
  String get backupVideos => 'Videolar da yedeklensin';

  @override
  String backupResume(int n) {
    return 'Yarım kalan $n dosyayı sürdür';
  }

  @override
  String get backupHistory => 'Yedekleme geçmişi';

  @override
  String get backupHistoryEmpty => 'Bu bilgisayara henüz bir şey yedeklenmedi';

  @override
  String get backupNoSpace =>
      'Bilgisayarda yer kalmadı. Yer açın ya da başka bir klasör seçin.';

  @override
  String get pcAlertsTitle => 'Telefona gelen uyarılar';

  @override
  String get pcAlertDisk => 'Disk dolunca';

  @override
  String get pcAlertDiskSubtitle =>
      '10 GB’tan ya da diskin %10’undan az yer kalınca';

  @override
  String get pcAlertBattery => 'Pil azalınca';

  @override
  String get pcAlertBatterySubtitle => 'Dizüstü şarjda değilken %20 ve %10’da';

  @override
  String get pcAlertsOld => 'Bilgisayardaki uygulamayı güncelleyin';

  @override
  String get pcAlertsNoPermission =>
      'Uyarıları görmek için telefonun ayarlarından bildirimlere izin verin';

  @override
  String get pcAlertJob => 'İzlenen işlem bitince';

  @override
  String get pcAlertJobSubtitle =>
      'İşlemler\'de ziline dokunduğunuz işlem bitince';

  @override
  String get processWatch => 'Bitince haber ver';

  @override
  String get processUnwatch => 'Haber vermekten vazgeç';

  @override
  String processWatched(String name) {
    return '$name bitince bildirim gelecek';
  }

  @override
  String get allowReply => 'Bilgisayardan yanıt ve düğmeler';

  @override
  String get allowReplyHint =>
      'Bilgisayardan sizin adınıza mesaj yanıtlanabilir';

  @override
  String replyHint(String name) {
    return '$name için yanıt';
  }

  @override
  String get replySend => 'Yanıtı gönder';

  @override
  String replySent(String name) {
    return 'Yanıt gönderildi: $name';
  }

  @override
  String notificationActionDone(String name) {
    return 'Telefonda yapıldı: $name';
  }

  @override
  String get notificationChanged =>
      'Gönderilmedi, bildirim değişmiş ya da kapanmış';

  @override
  String get notificationLocked => 'Bu düğme için telefonun kilidini açın';

  @override
  String get replyNotAllowed =>
      'Telefonda Ayarlar → Erişim’den bilgisayardan yanıt ve düğmeleri açın';

  @override
  String get sendFilesPick =>
      'Hangi bilgisayara gitsin? İndirilenler klasörüne konur.';

  @override
  String sendFilesCount(int count) {
    return '$count dosya';
  }

  @override
  String get sendFilesNone => 'Gönderilecek dosya yok.';

  @override
  String sendFilesDone(String device) {
    return '$device bilgisayarının İndirilenler klasörüne gönderildi';
  }

  @override
  String sendFilesPartly(int done, int failed) {
    return '$done dosya gönderildi, $failed dosya gönderilemedi';
  }

  @override
  String get sendFilesCancelled => 'Gönderme durduruldu';

  @override
  String get sendFilesNoConnection => 'Bağlantı koptu, dosya gönderilemedi';

  @override
  String get sendFilesNoFolder =>
      'Bilgisayarda İndirilenler klasörüne ulaşılamadı';

  @override
  String get sendFilesBackground => 'Arka planda sürdür';

  @override
  String sendFilesProgress(int done, int total) {
    return '$done / $total dosya';
  }

  @override
  String get sendFilesLast => 'Son gönderilen';

  @override
  String get clipboardImagesToPhone =>
      'Bilgisayarda kopyalanan görseller de bu telefona gelsin';

  @override
  String get clipboardImagesFromPc =>
      'Bu bilgisayarda kopyalanan görseller de gitsin';

  @override
  String clipboardLastImageTooLarge(String time) {
    return 'Son: $time · Görsel çok büyük olduğu için gönderilmedi';
  }

  @override
  String get clipboardImagesBoth => 'Görselleri de eşitle';

  @override
  String get findPhone => 'Telefonumu bul';

  @override
  String get findPhoneHint => 'Telefon sessizdeyken de yüksek sesle çalar';

  @override
  String get findPhoneRinging =>
      'Telefon çalıyor. Kilidi açılınca ya da iki dakika sonra susar.';

  @override
  String get findPhoneStart => 'Çaldır';

  @override
  String get findPhoneStop => 'Sustur';

  @override
  String get findPhoneOff =>
      'Telefonda bu özellik kapalı. Telefonda Ayarlar → Bu telefona erişim bölümünden açın.';

  @override
  String get findPhoneAllowHint =>
      'Eşleşmiş bilgisayarlar telefonu sessizdeyken de çaldırabilir';

  @override
  String get automations => 'Otomasyonlar';

  @override
  String get automationNew => 'Yeni kural';

  @override
  String get automationAdd => 'Ekle';

  @override
  String get automationHint =>
      'Örneğin: telefon evden çıkınca bu bilgisayarı kilitle';

  @override
  String automationLeft(String name, int minutes) {
    return '$name $minutes dakikadır ağda yoksa';
  }

  @override
  String automationArrived(String name) {
    return '$name ağa geri gelince';
  }

  @override
  String get automationNoDevice => 'Eşleşmesi kaldırılmış cihaz';

  @override
  String get automationNotSeen =>
      'Cihaz bu ağda henüz görülmedi. Bir kez bağlanınca kural çalışır.';

  @override
  String get automationLock => 'Bilgisayarı kilitle';

  @override
  String get automationSleep => 'Bilgisayarı uyut';

  @override
  String get automationMute => 'Sesi kapat';

  @override
  String get automationUnmute => 'Sesi aç';

  @override
  String get automationRemove => 'Kuralı sil';

  @override
  String get automationRemoveConfirm => 'Bu kural silinsin mi?';

  @override
  String get automationWhen => 'Ne zaman';

  @override
  String get automationWhenLeft => 'Cihaz ağdan çıkınca';

  @override
  String get automationWhenArrived => 'Cihaz ağa geri gelince';

  @override
  String get automationDevice => 'Cihaz';

  @override
  String get automationWait => 'Ne kadar süre yoksa';

  @override
  String automationMinutes(int count) {
    return '$count dakika';
  }

  @override
  String get automationDo => 'Ne yapılsın';

  @override
  String get automationNetworkNote =>
      'Telefonun Wi-Fi\'si kapanırsa da ağdan çıkmış sayılır.';

  @override
  String automationTime(String days, String time) {
    return '$days, saat $time';
  }

  @override
  String automationBattery(int percent) {
    return 'Pil %$percent düzeyine inince';
  }

  @override
  String get automationEveryDay => 'Her gün';

  @override
  String get automationWeekdays => 'Hafta içi';

  @override
  String get automationShutdown => 'Bilgisayarı kapat';

  @override
  String get automationWhenTime => 'Belli bir saatte';

  @override
  String get automationWhenBattery => 'Bilgisayarın pili azalınca';

  @override
  String get automationLevel => 'Pil düzeyi';

  @override
  String automationClock(String time) {
    return 'Saat: $time';
  }

  @override
  String get automationTimeNote =>
      'Bilgisayar uykudaysa kural çalışmaz. Kapatmadan iki dakika önce haber verilir, iptal edebilirsiniz.';

  @override
  String get automationBatteryNote =>
      'Bilgisayar prizdeyken çalışmaz. Kapatmadan iki dakika önce haber verilir, iptal edebilirsiniz.';

  @override
  String get automationHistory => 'Kural geçmişi';

  @override
  String get automationHistoryEmpty => 'Henüz çalışan kural yok.';

  @override
  String get automationHistoryError => 'Geçmiş okunamadı.';

  @override
  String get automationNoSession =>
      'Yapılamadı: kullanıcı oturumu açık değildi';

  @override
  String get automationFailed => 'Yapılamadı';

  @override
  String get pcAlertMessage => 'Mesaj gelince';

  @override
  String get pcAlertMessageSubtitle => 'Uygulama kapalıyken de bildirilir';

  @override
  String get pcAlertRule => 'Otomasyon çalışınca';

  @override
  String get pcAlertRuleSubtitle =>
      'Bilgisayardaki kurallardan biri bir şey yapınca';

  @override
  String get capNeedsNetwork => 'Wi-Fi gerekir';

  @override
  String get presenceBluetoothConnected => 'Bluetooth ile bağlı';

  @override
  String get allowBluetooth => 'Bluetooth\'tan bağlantı';

  @override
  String get allowBluetoothHint =>
      'Wi-Fi yokken telefon Bluetooth\'tan bağlanır. Ekran, dosyalar ve ses Wi-Fi ister.';

  @override
  String get btPairHint =>
      'Bluetooth\'tan eşleşeceksiniz. Bilgisayarda Cihaz ekle\'yi açıp çıkan kodu yazın.';

  @override
  String get btTunnelFailed =>
      'Bluetooth\'tan ulaşılamadı. Bilgisayarda Uzaktan Kontrol\'ün güncel, Bluetooth\'un açık olduğuna bakın.';

  @override
  String get btPadOnly =>
      'Bluetooth\'tayken oyun kolu, telefonun Bluetooth kolu olarak çalışır.';

  @override
  String get errNeedsNetwork =>
      'Bu, Bluetooth bağlantısında çalışmaz. Wi-Fi\'ye bağlanıp yeniden deneyin.';

  @override
  String get linkTitle => 'Bağlantı yolu';

  @override
  String get linkAuto => 'Otomatik';

  @override
  String get linkAutoHint => 'Önce Wi-Fi, ulaşılamazsa Bluetooth';

  @override
  String get linkNetwork => 'Wi-Fi / ağ';

  @override
  String get linkNetworkHint => 'Bütün özellikler çalışır';

  @override
  String get linkBluetooth => 'Bluetooth';

  @override
  String get linkBluetoothHint =>
      'Ekran, dosyalar ve bilgisayarın sesi kapalıdır';

  @override
  String get linkInUse => 'Kullanılıyor';

  @override
  String get linkSessionOnly => 'Bağlantı kapanınca seçim Otomatik\'e döner.';

  @override
  String get linkFellBack =>
      'Seçtiğiniz bağlantı kurulamadı, Otomatik\'e dönüldü.';

  @override
  String get linkChooseFailed => 'Bu bağlantı kurulamadı, önceki sürüyor.';

  @override
  String get linkStopsStream => 'Bluetooth\'a geçince ekran yayını durur.';

  @override
  String get linkSwitch => 'Geç';

  @override
  String get screenNoVideo =>
      'Bağlantı kuruldu ama görüntü gelmiyor. Bilgisayarın ekranını açıp yeniden deneyin.';

  @override
  String get homeControlsTitle => 'Ana ekran kısayolları';

  @override
  String get homeControlsUse => 'Kısayollar bu bilgisayarı yönetsin';

  @override
  String get homeControlsSubtitle =>
      'Ana ekrana ve hızlı ayarlara eklediğiniz düğmeler bu bilgisayarda çalışır';

  @override
  String get mediaPlay => 'Oynat';

  @override
  String get mediaPause => 'Duraklat';

  @override
  String get mediaUntitled => 'Adsız medya';

  @override
  String get callTitle => 'Gelen arama';

  @override
  String callTitleFrom(String caller) {
    return 'Gelen arama: $caller';
  }

  @override
  String callDetail(String app, String device) {
    return '$app · $device';
  }

  @override
  String get callUnknown => 'Bilinmeyen arayan';

  @override
  String get callSilence => 'Sustur';

  @override
  String callSilenceLabel(String caller) {
    return 'Telefonun zilini sustur: $caller';
  }

  @override
  String get callSilenced => 'Zil susturuldu';

  @override
  String get callSilenceFailed => 'Telefon zili susturmaya izin vermedi';

  @override
  String get callHide => 'Gizle';

  @override
  String get callShow => 'Gelen aramaları bu PC\'de göster';

  @override
  String get callShowHint =>
      'Telefon çalınca arayan burada görünür, zili buradan susturabilirsiniz';

  @override
  String get callShowNeedsPhone =>
      'Önce telefonda Ayarlar → Bu telefona erişim → Gelen aramaları paylaş\'ı açın';

  @override
  String get callShare => 'Gelen aramaları paylaş';

  @override
  String get callShareHint =>
      'Eşleşmiş bilgisayarlar arayanın adını görür ve zili susturabilir';

  @override
  String get sectionCamera => 'Kamera';

  @override
  String get cameraOverview => 'Telefonu bilgisayarın kamerası olarak kullanın';

  @override
  String get cameraHowTitle => 'Kamerayı telefonda başlatın';

  @override
  String get cameraHowSteps =>
      '1. Telefonda Uzaktan Kontrol\'ü açın.\n2. Ayarlar → Bu cihaz sayfasında Telefonu kamera yap\'a dokunun.\n3. Bu bilgisayarı seçip Kamerayı başlat\'a dokunun.';

  @override
  String get cameraPrivacy => 'Kamerayı yalnız telefondan başlatabilirsiniz.';

  @override
  String get cameraReadyTitle => 'Telefonun kamerası hazır';

  @override
  String get cameraShow => 'Görüntüyü aç';

  @override
  String get cameraPreview => 'Telefonun kamera görüntüsü';

  @override
  String get cameraConnecting => 'Kamera görüntüsü bekleniyor…';

  @override
  String get cameraLive => 'Kamera açık';

  @override
  String get cameraNoVideo =>
      'Bağlantı kuruldu ama görüntü gelmiyor. Kamerayı telefondan kapatıp yeniden başlatın.';

  @override
  String cameraStats(int fps, int ms) {
    return 'Kamera açık · $fps kare/sn · $ms ms';
  }

  @override
  String get cameraFacing => 'Kamera';

  @override
  String get cameraFront => 'Ön';

  @override
  String get cameraBack => 'Arka';

  @override
  String get cameraResolution => 'Çözünürlük';

  @override
  String get cameraRotation => 'Görüntüyü döndür';

  @override
  String get cameraRotate => 'Döndür';

  @override
  String get cameraClose => 'Kamerayı kapat';

  @override
  String get cameraCloseHint =>
      'Yeniden açmak için telefonda başlatmanız gerekir.';

  @override
  String get cameraEndTimeout => 'Kamera 5 dakika kullanılmadığı için kapandı.';

  @override
  String get cameraEndInUse =>
      'Kamera başka bir uygulamada kullanıldığı için kapandı.';

  @override
  String get cameraEndPermission => 'Telefonda kamera izni verilmemiş.';

  @override
  String get cameraEndConnection => 'Bağlantı koptuğu için kamera kapandı.';

  @override
  String get cameraEndError => 'Kamera kapandı. Yeniden başlatın.';

  @override
  String get cameraPhoneTitle => 'Telefonu kamera yap';

  @override
  String get cameraPhoneHint =>
      'Görüntü seçtiğiniz bilgisayarda açılır, ses gitmez';

  @override
  String get cameraTarget => 'Görecek bilgisayar';

  @override
  String get cameraNoPc =>
      'Eşleşmiş bilgisayar yok. Önce bir bilgisayar eşleştirin.';

  @override
  String get cameraAgentOff =>
      'Önce Erişim ayarlarından bu telefonu uzaktan kontrole açın.';

  @override
  String get cameraUnsupported => 'Bu telefonda kullanılabilir kamera yok.';

  @override
  String get cameraStart => 'Kamerayı başlat';

  @override
  String get cameraStop => 'Kamerayı durdur';

  @override
  String cameraWaiting(String name) {
    return '$name bekleniyor. Bilgisayarda bu telefonun Kamera sayfasını açın.';
  }

  @override
  String cameraSeen(String name) {
    return '$name kamerayı görüyor';
  }

  @override
  String get cameraNeedsPermission =>
      'Kamera izni verilmedi. Telefonun ayarlarından izin verebilirsiniz.';

  @override
  String get cameraOpenSettings => 'Ayarları aç';

  @override
  String get cameraStartFailed =>
      'Kamera başlatılamadı. Uygulamayı yeniden açıp deneyin.';

  @override
  String get cameraPowerHint =>
      'Telefon ısınır ve pili hızlı biter, şarja takın.';

  @override
  String get cameraEverywhere => 'Bütün uygulamalarda kullan';

  @override
  String get cameraEverywhereHint =>
      'Zoom ve Teams\'te Remote Control Kamera adıyla çıkar';

  @override
  String get cameraEverywhereOn =>
      'Görüşme uygulamasında Remote Control Kamera\'yı seçin';

  @override
  String get cameraEverywhereWindows11 => 'Bunun için Windows 11 gerekir.';

  @override
  String get cameraEverywhereNotInstalled =>
      'Bu özellik kurulu değil. Remote Control\'ü kurulum dosyasından yeniden kurun.';

  @override
  String get cameraEverywhereDenied =>
      'Windows izin vermedi. Ayarlar → Gizlilik ve güvenlik → Kamera\'da masaüstü uygulamalarına izin verin.';

  @override
  String get cameraEverywhereFailed =>
      'Kamera öteki uygulamalara açılamadı. Anahtarı kapatıp yeniden açın.';

  @override
  String get pairingNeedsApproval => 'Yeni cihaz eklemek için onay gerekiyor';

  @override
  String get elevationNeeded => 'Yönetici onayı gerekiyor';

  @override
  String elevationLimitOther(String user, String names) {
    return '$user hesabında sınır yok, ama $names hesabında süre sınırı var.';
  }

  @override
  String elevationLimitOf(String names) {
    return '$names hesabında süre sınırı var.';
  }

  @override
  String elevationLimitSelf(String user) {
    return 'Bilgisayarda açık olan $user hesabında süre sınırı var.';
  }

  @override
  String get elevationByAdmin =>
      'Bir Windows yönetici hesabıyla onaylanır. Parola saklanmaz.';

  @override
  String get elevationByParent =>
      'Ebeveyn parolasıyla onaylanır. Parola saklanmaz.';

  @override
  String get elevationAccountRequired =>
      'Bir hesapta süre sınırı var. Bir Windows yönetici hesabının adını ve parolasını girin.';

  @override
  String get elevationNotAdmin =>
      'Bu hesapla açılmaz. Süre sınırı olmayan bir Windows yönetici hesabı kullanın.';

  @override
  String get elevationAccountBody =>
      'Süre sınırı olduğu için bir Windows yönetici hesabının adını ve parolasını girin. Parola saklanmaz.';

  @override
  String get elevationAccountLabel => 'Yönetici hesabının adı';

  @override
  String get managedDevice => 'Yönettiğiniz cihaz';

  @override
  String get managedPerson => 'Kişi';

  @override
  String get managedHere => 'Şu an kullandığınız cihaz';

  @override
  String get managedNow => 'Değişiklikler hemen uygulanır';

  @override
  String get managedChoose => 'Hangi cihazı yöneteceksiniz?';

  @override
  String get managedChooseHint =>
      'Değişiklikler yalnız seçtiğiniz cihazda geçer.';

  @override
  String get managedGuardYou => 'Kuralları siz yönetiyorsunuz';

  @override
  String get managedGuardNo => 'Yetkin yok';

  @override
  String get managedThisPhone => 'Bu telefon';

  @override
  String get managedPhoneNo =>
      'Bu telefonun süresini eşli bir cihazdan koyabilirsiniz';

  @override
  String get sectionBalance => 'Dijital denge';

  @override
  String get balanceAbsent => 'Bu bilgisayarda kurulu değil';

  @override
  String get balanceAbsentHow =>
      'Bilgisayarda Uzaktan Kontrol\'ü açıp Dijital denge sayfasında Kur\'a basın.';

  @override
  String get balanceAbsentLimits =>
      'Önceki sınırlar şu an çalışmıyor, kurunca geri gelir.';

  @override
  String get balanceNotRunning => 'Çalışmıyor, sınırlar uygulanmıyor';

  @override
  String get overviewBalance => 'Bilgisayarda geçen süre ve günlük sınır';

  @override
  String get balanceUnsupported =>
      'Bu bilgisayarda dijital denge kullanılamıyor.';

  @override
  String balanceMinutes(int m) {
    return '$m dk';
  }

  @override
  String balanceHours(int h) {
    return '$h sa';
  }

  @override
  String balanceHoursMinutes(int h, int m) {
    return '$h sa $m dk';
  }

  @override
  String get auditBalanceSave => 'Günlük sınır kaydedildi';

  @override
  String get auditBalanceRemove => 'Günlük sınır kaldırıldı';

  @override
  String get auditBalanceSkip => 'Bugün uygulama';

  @override
  String get auditBalanceAlign => 'Sayılan gün düzeltildi';

  @override
  String get auditBalanceReached => 'Günlük süre doldu';

  @override
  String get auditBalanceClock => 'Bilgisayarın saati değişti';

  @override
  String get auditWhyAccount => 'Yönetici hesabı gerekli';

  @override
  String get auditWhyNotAdmin => 'Hesap uygun değil';

  @override
  String get auditWhyLimited => 'Süre sınırı kondu';

  @override
  String get auditByAccount => 'Windows yönetici hesabı';

  @override
  String get pcAlertClock => 'Bilgisayarın saati değişince';

  @override
  String get pcAlertClockSubtitle =>
      'Süre sınırı varken saat beklenmedik biçimde ileri ya da geri alınırsa';

  @override
  String get balanceAskSent => 'Ek süre istendi';

  @override
  String get balanceAskSentHint => 'Yanıt gelince bu bilgisayarda yazacak.';

  @override
  String get balanceAskFailed => 'Ek süre istenemedi';

  @override
  String get pcAlertAsk => 'Ek süre istenince';

  @override
  String get pcAlertAskSubtitle =>
      'Süre sınırı olan kişi bilgisayardan ek süre isterse';

  @override
  String get auditBalanceAsk => 'Ek süre istendi';

  @override
  String get auditBalanceAnswer => 'Ek süre isteği yanıtlandı';

  @override
  String get auditBalanceHours => 'Kullanım saatleri değiştirildi';

  @override
  String get auditBalanceExempt => 'Sınıra sayılmayan uygulama değiştirildi';

  @override
  String get screenAdminConnectOff =>
      'Bilgisayarda izin kapalı, \"ekran izleniyor\" yazısı görünmeye devam eder. İzni bilgisayarda Ayarlar → Bu PC\'ye erişim bölümünden verin.';

  @override
  String get screenStartWithIndicator => 'Göstergeyle başlat';

  @override
  String get adminModeIsOn => 'Yönetici Modu açık';

  @override
  String get elevationParentBody =>
      'Süre sınırı olduğu için ebeveyn parolasını girin. Parola saklanmaz.';

  @override
  String get elevationParentLabel => 'Ebeveyn parolası';

  @override
  String get elevationUseAccount => 'Windows hesabıyla aç';

  @override
  String get elevationUseParent => 'Ebeveyn parolasıyla aç';

  @override
  String get elevationBlank =>
      'Bu Windows hesabının parolası yok. Windows\'ta bir parola koyun ya da ebeveyn parolasını kullanın.';

  @override
  String get pcAlertParent => 'Ebeveyn parolası sıfırlanınca';

  @override
  String get pcAlertParentSubtitle =>
      'Kararan ekran kapatılırsa da haber verilir';

  @override
  String get auditBalanceShare => 'Ortak hesap ayarı değiştirildi';

  @override
  String get auditBalancePassword => 'Ebeveyn parolası ayarı';

  @override
  String get auditBalancePower => 'Ekran kararmışken şifreyle kapatıldı';

  @override
  String get auditBalanceShutdownLock => 'Kapatmadan önce şifre sorma ayarı';

  @override
  String get auditBalanceUnlock => 'Kararan ekranda parola girildi';

  @override
  String get auditBalanceShadeClosed => 'Kararan ekran kapatıldı';

  @override
  String get auditByParent => 'Ebeveyn parolası';

  @override
  String get auditWhyBlank => 'Windows hesabının parolası yok';

  @override
  String get balanceParentNoPhone =>
      'Önce bir telefon eşleştirin. Yoksa unuttuğunuz parolayı sıfırlayamazsınız.';

  @override
  String get balanceChildStarted => 'Bilgisayarı verdiniz';

  @override
  String get balanceChildStartedHint =>
      'Süre işlemeye başladı. Geri almak parola ister';

  @override
  String get balanceChildFailed => 'Verilemedi';

  @override
  String get auditBalanceChildOnly => 'Sürenin kime işlediğini değiştirme';

  @override
  String get auditBalanceChildOn => 'Bilgisayar birine verildi';

  @override
  String get auditBalanceChildOff => 'Bilgisayar geri alındı';

  @override
  String get auditBalanceHolidays => 'Tatilleri değiştirme';

  @override
  String get auditBalanceKidSave => 'Kişi kaydedildi';

  @override
  String get auditBalanceKidRemove => 'Kişi silindi';

  @override
  String get auditBalanceProfile => 'Hesabı kullanan kişi değişti';

  @override
  String get auditBalanceOff => 'Süre sınırı hizmeti kapalıydı';

  @override
  String get auditBalanceNewAccount => 'Sınırsız yeni hesap';

  @override
  String get auditBalanceQuick => 'Telefondan hızlı işlem';

  @override
  String get auditBalanceQuickKey => 'Hızlı işlem onayı değişti';

  @override
  String get auditBalanceGate => 'İzinli ve engelli uygulamalar değişti';

  @override
  String get auditBalanceAppAnswer => 'Uygulama izni isteği yanıtlandı';

  @override
  String get auditBalanceCategory => 'Uygulamanın kategorisi değiştirildi';

  @override
  String get auditBalanceHomework => 'Ödev saati değiştirildi';

  @override
  String get auditBalanceBreaks => 'Mola ayarı değiştirildi';

  @override
  String get auditBalanceTaskSave => 'Görev kaydedildi';

  @override
  String get auditBalanceTaskRemove => 'Görev silindi';

  @override
  String get auditBalanceTaskAnswer => 'Görev yanıtlandı';

  @override
  String get allBalanceTitle => 'Bütün bilgisayarlarda bugün';

  @override
  String get allBalanceLoading => 'Bağlanılıyor…';

  @override
  String get sectionNetworkGuard => 'Güvenlik ağı';

  @override
  String get overviewNetworkGuard => 'Bu cihazda kapalı siteler';

  @override
  String get networkGuardLocal => 'Kuralları hangi cihazın göndereceğini seçin';

  @override
  String get networkGuardInstall => 'Kurulu değil';

  @override
  String get networkGuardUpdate => 'Yeni sürüm var';

  @override
  String get networkGuardAlertOffer =>
      'Güvenlik ağı durursa bildirim gelsin mi?';

  @override
  String get pcAlertGuard => 'Güvenlik ağı durunca';

  @override
  String get pcAlertGuardSubtitle => 'Bu telefon yöneticiyse haber verilir';

  @override
  String get guardHubHint => 'Seçtiğiniz siteleri kapatır';

  @override
  String get guardHubIntro =>
      'Seçtiğiniz siteleri bu cihazda ya da eşli cihazlarda kapatır. Eklentiyi siteleri kapatacağınız cihaza kurun.';

  @override
  String get guardHubDevices => 'Denetlenebilecek cihazlar';

  @override
  String get guardHubNoReach => 'Ulaşılamadı, yeniden denemek için dokunun';

  @override
  String get guardHubAbsent => 'Kurulu değil';

  @override
  String get guardHubNoManager => 'Kurulu, yönetici seçilmemiş';

  @override
  String get guardHubOther => 'Kuralları başka bir cihaz yönetiyor';

  @override
  String get guardHubManaged => 'Kuralları bu cihaz yönetiyor';

  @override
  String get guardHubProblem => 'Kurallar uygulanamıyor';

  @override
  String get guardHubStopped => 'Çalışmıyor, bütün siteler açık';

  @override
  String guardHubHow(String device) {
    return '$device cihazında Uzaktan Kontrol\'ü açıp Güvenlik ağı sayfasından kurun.';
  }

  @override
  String get guardHubInstall => 'Bu cihaza kur';

  @override
  String get guardHubInstalled => 'Bu cihazda kurulu';

  @override
  String get guardRemove => 'Güvenlik ağını bu cihazdan kaldır';

  @override
  String get guardRemoveHint => 'Uzaktan Kontrol kurulu kalır';

  @override
  String get guardRemoveTitle => 'Güvenlik ağı kaldırılsın mı?';

  @override
  String get guardRemoveBody =>
      'Bu cihazdaki kurallar silinir ve bütün siteler açılır. Yönetici telefonuna haber gider.';

  @override
  String get guardRemoveYes => 'Kaldır';

  @override
  String get guardRemoveFailed => 'Güvenlik ağı kaldırılamadı';

  @override
  String get callAnswer => 'Yanıtla';

  @override
  String callAnswerLabel(String caller) {
    return 'Aramayı telefonda yanıtla: $caller';
  }

  @override
  String get callDecline => 'Reddet';

  @override
  String callDeclineLabel(String caller) {
    return 'Aramayı reddet: $caller';
  }

  @override
  String get callActionFailed => 'Telefon bunu yapamadı, telefondan deneyin';

  @override
  String get callActionsAllow => 'Bilgisayardan yanıtlama';

  @override
  String get callActionsAllowHint =>
      'Eşleşmiş bilgisayarlar aramayı açabilir ya da reddedebilir. Konuşma telefonda sürer.';

  @override
  String get btBackground => 'Arka planda bağlı kal';

  @override
  String get btBackgroundHint =>
      'Başka uygulamaya geçince ya da ekran kapanınca bağlantı sürer';

  @override
  String get lookLanguage => 'Dil';

  @override
  String get comboSpace => 'Boşluk';

  @override
  String get quickApproveUnavailable => 'Parmak izi kullanılamıyor';

  @override
  String get rootDesktop => 'Masaüstü';

  @override
  String get rootDocuments => 'Belgeler';

  @override
  String get rootDownloads => 'İndirilenler';

  @override
  String get rootPictures => 'Resimler';

  @override
  String get rootInternal => 'Dahili depolama';

  @override
  String get rootSdCard => 'SD kart';

  @override
  String get rootLocalDisk => 'Yerel Disk';

  @override
  String get rootRemovable => 'Çıkarılabilir Disk';

  @override
  String get updateGroup => 'Güncelleme';

  @override
  String get updateAuto => 'Yeni sürümleri denetle';

  @override
  String get updateAutoHint =>
      'Günde bir kez yeni sürüme bakar. Hiçbir bilginiz gönderilmez.';

  @override
  String get updateCheckNow => 'Şimdi denetle';

  @override
  String get updateChecking => 'Denetleniyor…';

  @override
  String get updateNone => 'Uygulama güncel.';

  @override
  String get updateNoRelease => 'Henüz yayımlanmış bir sürüm yok.';

  @override
  String updateNew(String version) {
    return 'Yeni sürüm hazır: $version';
  }

  @override
  String get updateInstall => 'Kur';

  @override
  String get updateRetry => 'Yeniden dene';

  @override
  String get updateLater => 'Sonra';

  @override
  String get updateNotes => 'Yenilikler';

  @override
  String get updateHintPc =>
      'Kurulurken uygulama kapanır, bitince kendisi açılır.';

  @override
  String get updateHintPhone =>
      'İndirilince Android kurmak için onayınızı ister.';

  @override
  String updateDownloading(int percent) {
    return 'İndiriliyor: %$percent';
  }

  @override
  String get updatePreparing => 'Hazırlanıyor…';

  @override
  String get updateStarted =>
      'Kurulum başladı. Uygulama kapanır, bitince kendisi açılır.';

  @override
  String get updateWaiting => 'Android\'in kurma onayı bekleniyor.';

  @override
  String get updatePermission =>
      'Açılan ayarda bu uygulamaya yükleme izni verin, sonra yeniden deneyin.';

  @override
  String get updateCancelled => 'Onay verilmedi, güncelleme kurulmadı.';

  @override
  String get updateOffline =>
      'Yeni sürüme bakılamadı. İnternet bağlantınıza bakın.';

  @override
  String get updateUntrusted =>
      'İndirilen dosya güvenlik kontrolünden geçmedi, kurulmadı.';

  @override
  String get updateBusy => 'Başka bir güncelleme sürüyor.';

  @override
  String get updateFailed => 'Güncelleme tamamlanamadı.';

  @override
  String updateLastFailed(String version) {
    return '$version sürümü kurulamadı, önceki sürüm çalışıyor.';
  }

  @override
  String get updateUnsupported =>
      'Bu kopya kendini güncelleyemez. Yeni sürümü elle kurun.';

  @override
  String get sectionFolderSync => 'Klasör eşitleme';

  @override
  String get overviewFolderSync => 'Bir klasör iki cihazda hep aynı kalsın';

  @override
  String get syncIntro =>
      'İki klasör hep aynı kalır. Birinde sildiğiniz dosya ötekinden de silinir, 30 gün Silinenler klasöründe durur.';

  @override
  String get syncAdd => 'Klasör ekle';

  @override
  String get syncPickPhone => 'Önce telefondaki klasörü seçin';

  @override
  String get syncAccess =>
      'Klasörleri okuyup yazmak için “Tüm dosyalara erişim” izni gerekir';

  @override
  String get syncUnsupported =>
      'Bu klasör eşitlenemez. Telefonun deposundan bir klasör seçin.';

  @override
  String get syncWhole =>
      'Bütün depolama eşitlenemez. İçinden bir klasör seçin.';

  @override
  String get syncOverlap => 'Bu klasör zaten eşitlenen bir klasörle iç içe';

  @override
  String syncPhoneSide(String path) {
    return 'Telefon: $path';
  }

  @override
  String syncPcSide(String path) {
    return 'Bilgisayar: $path';
  }

  @override
  String get syncNow => 'Şimdi eşitle';

  @override
  String get syncAuto => 'Ev ağında kendiliğinden eşitle';

  @override
  String get syncAutoHint =>
      'Değişiklikler birkaç dakika içinde geçer, uygulama kapalıyken 15 dakikayı bulabilir';

  @override
  String get syncNever => 'Henüz eşitlenmedi';

  @override
  String get syncChecking => 'Klasörler karşılaştırılıyor…';

  @override
  String syncRunning(int done, int total, String name) {
    return '$done / $total · $name';
  }

  @override
  String syncSame(String when) {
    return '$when: değişiklik yok';
  }

  @override
  String syncResult(String when, int sent, int received, int trashed) {
    return '$when: $sent gönderildi, $received alındı, $trashed çöpe taşındı';
  }

  @override
  String syncConflicts(int n) {
    return '$n dosya iki yanda da değişmişti, iki hâli de duruyor';
  }

  @override
  String syncFailed(int n) {
    return '$n dosya eşitlenemedi, sonra yeniden denenir';
  }

  @override
  String syncSkipped(int n) {
    return '$n dosyanın adında Windows\'un kabul etmediği karakter var. Telefonda adlarını değiştirin.';
  }

  @override
  String syncAsk(int n) {
    return '$n dosya silinmiş görünüyor. Yanlışlık olabilir diye eşitleme durdu.';
  }

  @override
  String get syncAskDelete => 'Karşıda da çöpe taşı';

  @override
  String get syncAskRestore => 'Geri kopyala';

  @override
  String get syncRemove => 'Eşitlemeyi kaldır';

  @override
  String get syncRemoveTitle => 'Bu klasörün eşitlemesi kaldırılsın mı?';

  @override
  String get syncRemoveBody => 'Dosyalar iki cihazda da olduğu gibi kalır.';

  @override
  String get syncErrorFolder =>
      'Bilgisayardaki klasör bulunamadı, hiçbir şey değişmedi';

  @override
  String get syncErrorLocal =>
      'Telefondaki klasör bulunamadı, hiçbir şey değişmedi';

  @override
  String get syncErrorPhoneSpace => 'Telefonda yer kalmadı';

  @override
  String get syncErrorTooMany => 'Klasörde 50.000\'den fazla dosya var';

  @override
  String get syncErrorConnection =>
      'Bilgisayara ulaşılamadı, kalanı sonra eşitlenir';

  @override
  String get syncErrorOther => 'Eşitleme tamamlanamadı';

  @override
  String get syncCancelled => 'Durduruldu, kalanı sonra eşitlenir';

  @override
  String get screenRecordStart => 'Ekranı kaydet';

  @override
  String get screenRecordStop => 'Kaydı durdur ve kaydet';

  @override
  String screenRecordFile(String name, String date) {
    return 'Ekran kaydı $name $date';
  }

  @override
  String get screenRecordStarted =>
      'Kayıt başladı, ses kaydedilmez. Karşı cihazda kaydedildiği yazar.';

  @override
  String screenRecordSaved(String path) {
    return 'Kayıt kaydedildi: $path';
  }

  @override
  String screenRecordSavedMany(int count, String path) {
    return 'Kayıt $count dosya olarak kaydedildi: $path';
  }

  @override
  String get screenRecordEmpty => 'Kaydedilecek görüntü gelmedi';

  @override
  String get screenRecordFailed => 'Kayıt kaydedilemedi';

  @override
  String get screenRecordNoIndicator =>
      'Karşı cihaz \"kaydediliyor\" yazısını gösteremediği için kayıt başlamadı. Bilgisayarda oturumun, telefonda bildirimlerin açık olduğuna bakın.';

  @override
  String get screenRecordUnsupported => 'Bu cihazın ekranı kaydedilemiyor';

  @override
  String get auditScreenRecord => 'Ekran kaydı';

  @override
  String get guestAccess => 'Misafir erişimi';

  @override
  String get guestAccessHint => 'Birine bir süreliğine ekranınızı gösterin';

  @override
  String get guestCreate => 'Misafir kodu';

  @override
  String get guestPickTitle => 'Misafir ne kadar izlesin?';

  @override
  String get guestPickBody =>
      'Misafir yalnız ekranınızı görür, hiçbir şeye dokunamaz.';

  @override
  String guestOffer(String time) {
    return 'Misafir $time boyunca yalnız ekranınızı görür.';
  }

  @override
  String guestLeft(String time) {
    return 'Misafir · $time kaldı';
  }

  @override
  String get guestMark => 'Misafir';

  @override
  String get guestHere =>
      'Bu cihazda misafirsiniz, yalnız ekranını görürsünüz. Süre dolunca bağlantı kapanır.';

  @override
  String get guestEnded =>
      'Misafir süreniz bitti. Yeniden görmek için cihazın sahibinden yeni bir kod isteyin.';

  @override
  String guestSasBody(String clientName) {
    return '$clientName misafir olarak ekranınızı görmek istiyor. Kodlar aynıysa onaylayın, değilse reddedin.';
  }

  @override
  String get errGuestStrict =>
      'Sıkı mod açıkken misafir alınamaz. Önce sıkı modu kapatın.';

  @override
  String get errGuestOnly => 'Misafir yalnız ekranı izleyebilir.';

  @override
  String get errAlreadyPaired =>
      'Bu cihaz zaten eşleşmiş, misafir koduna gerek yok.';

  @override
  String get screenStopGuest => 'Misafir süresi doldu';

  @override
  String get screenViewOnly => 'Yalnız izleme';

  @override
  String get auditGuest => 'Misafir bağlandı';

  @override
  String get guestInvite => 'Davet et';

  @override
  String get voiceTitle => 'Sesli komut';

  @override
  String get voiceListening => 'Dinliyorum…';

  @override
  String get voiceStopped => 'Dinleme durdu';

  @override
  String get voiceRunning => 'Yapılıyor…';

  @override
  String get voiceDone => 'Tamam';

  @override
  String get voiceWhich => 'Hangi cihazda?';

  @override
  String voiceConfirm(String action, String device) {
    return '$device: $action. Kaydedilmemiş işler kaybolabilir.';
  }

  @override
  String get voiceExamples =>
      '\"Bilgisayarı kilitle\", \"Sesi yüzde 30 yap\", \"Spotify\'ı aç\" ya da \"Telefonumu bul\" deyin';

  @override
  String get voiceAgain => 'Yeniden söyle';

  @override
  String get voiceNotUnderstood => 'Bu komutu tanımıyorum.';

  @override
  String get voiceNoDevice => 'Bu komuta uygun eşleşmiş cihaz yok.';

  @override
  String voiceUnsupported(String device) {
    return '$device bunu yapamıyor.';
  }

  @override
  String voiceAppMissing(String name) {
    return '\"$name\" adlı bir uygulama bulunamadı.';
  }

  @override
  String get voiceLocked => 'Kilitlendi';

  @override
  String voiceShutdownIn(int seconds) {
    return '$seconds saniye sonra kapanacak. Vazgeçmek için \"Kapatmayı iptal et\" deyin.';
  }

  @override
  String voiceRestartIn(int seconds) {
    return '$seconds saniye sonra yeniden başlayacak. Vazgeçmek için \"Yeniden başlatmayı iptal et\" deyin.';
  }

  @override
  String get voicePowerCancelled => 'Kapatma iptal edildi';

  @override
  String get voiceNothingPending => 'Bekleyen bir kapatma yok';

  @override
  String voiceVolume(int volume) {
    return 'Ses %$volume';
  }

  @override
  String get voiceMuted => 'Ses kapatıldı';

  @override
  String get voiceRinging => 'Telefon çalıyor';

  @override
  String voiceOpened(String app) {
    return '$app açılıyor';
  }

  @override
  String get voiceNeedsMic =>
      'Sesli komut için mikrofon izni verin. Telefonun ayarlarından verebilirsiniz.';

  @override
  String get voiceUnavailable =>
      'Bu telefonda konuşma tanıma hizmeti yok ya da kapalı.';

  @override
  String get voiceNoLanguage =>
      'Telefonunuz bu dilde konuşmayı tanımıyor. Dil paketini telefonun ayarlarından indirin.';

  @override
  String get voiceNoMatch => 'Bir şey duyamadım.';

  @override
  String get voiceNetwork => 'Konuşma tanıma internete ulaşamadı.';

  @override
  String get voiceBusy => 'Mikrofon şu anda başka bir işte.';

  @override
  String get voiceFailed => 'Konuşma tanınamadı. Yeniden deneyin.';

  @override
  String get fingerTitle => 'Parmak iziyle onay';

  @override
  String get fingerRowHint => 'Parola yerine parmak izi';

  @override
  String get fingerHint => 'Kullanıcı adı ve parola yerine bu telefon onaylar';

  @override
  String get fingerGroup => 'Onay';

  @override
  String get fingerOff => 'Kapalı';

  @override
  String get fingerMethod => 'Onay yolu';

  @override
  String get fingerAny => 'Parmak izi veya telefon şifresi';

  @override
  String get fingerOnly => 'Yalnız parmak izi';

  @override
  String get fingerOnlyHint => 'Telefonunuzun şifresini bilen başka biri varsa';

  @override
  String get fingerAdvice =>
      'Süre sınırı koyduğunuz bir bilgisayar var. O kişi telefonunuzun şifresini biliyorsa yalnız parmak izini seçin.';

  @override
  String get fingerAnyMissing =>
      'Bu Android sürümünde yalnız parmak izi çalışır';

  @override
  String get fingerOnlyMissing => 'Bu telefonda kayıtlı parmak izi yok';

  @override
  String get fingerMissing =>
      'Önce telefonunuza ekran kilidi ya da parmak izi ekleyin';

  @override
  String get fingerComputers => 'Bilgisayarlar';

  @override
  String get fingerPcOn => 'Parola bir daha sorulmaz';

  @override
  String get fingerPcOff => 'İlk onayda parola bir kez sorulur';

  @override
  String get fingerPcPrompt => 'Bu bilgisayar onayı kendi ekranında soruyor';

  @override
  String get fingerPcOld => 'Bu bilgisayardaki uygulamayı güncelleyin';

  @override
  String get fingerPcOffline => 'Şu an bağlı değil';

  @override
  String get fingerOpen => 'Aç';

  @override
  String get fingerClose => 'Kapat';

  @override
  String get fingerChanged => 'Bilgisayarlar parolayı bir kez daha soracak';

  @override
  String get fingerOnce => 'Bir kez sorulur, sonra parmak iziniz yeter.';

  @override
  String get fingerUsePassword => 'Parola ile onayla';

  @override
  String get auditElevationKey => 'Parmak iziyle onay ayarı';

  @override
  String get auditByKey => 'Telefonda parmak izi ya da şifre';

  @override
  String fingerSetup(String name) {
    return '$name için onayı aç';
  }

  @override
  String fingerOpened(String name) {
    return '$name için açıldı';
  }

  @override
  String fingerClosed(String name) {
    return '$name yeniden parola soracak';
  }

  @override
  String get auditWhySignature => 'Telefonun onayı doğrulanamadı';

  @override
  String get helpOnPc => 'Bilgisayarda';

  @override
  String get helpOnPhone => 'Telefonda';

  @override
  String get helpOnBoth => 'İki cihazda da';

  @override
  String get guideSkip => 'Geç';

  @override
  String get guideStart => 'Başla';

  @override
  String get guideNext => 'Devam';

  @override
  String get guideLater => 'Sonra';

  @override
  String get guideShowCode => 'Kodu göster';

  @override
  String guidePage(int n, int total) {
    return 'Sayfa $n / $total';
  }

  @override
  String get guideWelcome => 'Hoş geldiniz';

  @override
  String get guideWelcomeBody =>
      'Bilgisayarınızı telefondan, telefonunuzu bilgisayardan yönetin. Kurulumu birlikte yapalım.';

  @override
  String get guideDirection => 'Hangi cihaz yönetecek?';

  @override
  String get guideDirectionBody =>
      'Birini seçin. Öbür yönü sonra da ekleyebilirsiniz.';

  @override
  String get guidePhoneControls => 'Bu telefon yönetsin';

  @override
  String get guidePhoneControlled => 'Bu telefon yönetilsin';

  @override
  String get guidePcControls => 'Bu bilgisayar yönetsin';

  @override
  String get guidePcControlled => 'Bu bilgisayar yönetilsin';

  @override
  String get guideController => 'Yöneten';

  @override
  String get guideControlled => 'Yönetilen';

  @override
  String get guideFeatures => 'Neler yapabilirsiniz?';

  @override
  String get guideFxMouse => 'Fare ve klavye';

  @override
  String get guideFxPower => 'Ses ve güç';

  @override
  String get guideFxScreenBody =>
      'Öbür cihazın ekranını görün ve dokunarak kullanın.';

  @override
  String get guideFxFilesBody =>
      'Dosyalara bakın, açın, iki yönde de gönderin.';

  @override
  String get guideFxMouseBody =>
      'Telefonunuz bilgisayarın faresi ve klavyesi olur.';

  @override
  String get guideFxPowerBody =>
      'Sesi kısın, bilgisayarı kilitleyin ya da kapatın.';

  @override
  String get guideFxNotesBody =>
      'Telefonunuzun bildirimlerini bilgisayarda görün.';

  @override
  String get guideFxBalanceBody => 'Bilgisayara ve telefona günlük süre koyun.';

  @override
  String get guideArtMessage => 'Yeni mesaj';

  @override
  String get guideArtPhoto => 'Tatil.jpg';

  @override
  String get guideArtReport => 'Rapor.pdf';

  @override
  String get guideArtNotes => 'Notlar.txt';

  @override
  String get guideArtArrived => 'Geldi';

  @override
  String get guideArtMinutes => '45 dk';

  @override
  String get guideArtHours => '2 sa';

  @override
  String get guideArtLeft => 'Kalan süre';

  @override
  String get guideArtDaily => 'Günlük süre';

  @override
  String get guideFirst => 'İlk cihazınızı ekleyin';

  @override
  String get guideOpenAndShow => 'Uygulamayı açın ve kodu gösterin.';

  @override
  String get guidePressShow => 'Aşağıdaki Kodu göster düğmesine basın.';

  @override
  String get guideAddOnPc => 'Cihaz ekle’ye basıp kodu yazın.';

  @override
  String get guideAddOnPhone => 'Cihaz ekle’ye dokunup kodu okutun.';

  @override
  String get guideInstallPhone => 'Telefonda uygulama yoksa önce oraya kurun.';

  @override
  String get guideInstallPc => 'Bilgisayarda uygulama yoksa önce oraya kurun.';

  @override
  String get guideAgain => 'Rehberi yeniden aç';

  @override
  String get guideAgainHint => 'Dört sayfalık tanıtım';

  @override
  String get guideEnableTitle => 'Telefon uzaktan kontrole açılsın mı?';

  @override
  String get guideEnableBody =>
      'Kod ancak açıkken gösterilir. Ayarlar’dan kapatabilirsiniz.';

  @override
  String get guideEnableAction => 'Aç';

  @override
  String get devicesFirstTitle => 'Henüz cihaz yok';

  @override
  String get devicesFirstBody => 'İlk cihazınızı eklemek iki adım sürer.';

  @override
  String get devicesFirstHow => 'Nasıl eklerim?';
}
