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
  String get errUnreachable =>
      'Cihaza ulaşılamadı. Cihazın açık olduğunu, aynı ağda ya da VPN\'de bulunduğunu ve uygulamanın çalıştığını denetleyin.';

  @override
  String get errIdentityChanged =>
      'Cihazın kimliği değişti — güvenlik için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.';

  @override
  String get errRevoked =>
      'Bu cihazla eşleşme iptal edilmiş. Cihazı listeden kaldırıp yeniden eşleştirin.';

  @override
  String get errCommitment =>
      'Güvenlik doğrulaması başarısız oldu; bağlantıda araya giren biri olabilir. Güvendiğiniz bir ağda yeniden eşleştirin.';

  @override
  String get errRejected =>
      'Eşleştirme reddedildi ya da kodun süresi doldu. Cihazda yeni bir eşleştirme kodu oluşturup yeniden deneyin.';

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
      'Beklenmeyen bir hata oluştu. Yeniden deneyin; sürerse uygulamayı yeniden başlatın.';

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
      'Arka plan servisine bağlanılamadı: servis çalışmıyor ya da bu Windows kullanıcısının yetkisi yok. PC\'yi yeniden başlatın; düzelmezse uygulamayı yeniden kurun.';

  @override
  String get serviceRetry => 'Yeniden dene';

  @override
  String get pairingFailed => 'Eşleştirme tamamlanamadı';

  @override
  String get noPairedClients => 'Eşleşmiş kumanda yok';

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
      'Kaydedilmemiş işler kaybolabilir. Kapalıyken bir uygulama işlemi engelleyebilir.';

  @override
  String get confirmSleepTitle => 'Bilgisayar uyutulsun mu?';

  @override
  String get confirmHibernateTitle => 'Bilgisayar hazırda bekletilsin mi?';

  @override
  String get cannotWakeWarning =>
      'Bilgisayarı telefondan uyandıramazsınız; yeniden açmak için başına gitmeniz gerekir.';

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
    return 'Yeniden bağlanıyor… ($n. deneme)';
  }

  @override
  String get screenReconnecting => 'Bağlantı koptu — yeniden bağlanıyor…';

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
    return '$name kaldırılsın mı? Yeniden kullanmak için tekrar eşleştirmeniz gerekir.';
  }

  @override
  String get removeAction => 'Kaldır';

  @override
  String get errPairingFailed =>
      'Eşleştirme beklenmedik biçimde bitti. Yeniden deneyin; sürerse iki uygulamayı da güncelleyin.';

  @override
  String get errNotPaired =>
      'Cihaz bu kumandayı artık tanımıyor (eşleşme kaldırılmış). Cihazı listeden kaldırıp yeniden eşleştirin.';

  @override
  String get errVersion =>
      'Cihazdaki uygulama bu sürümle konuşamıyor. İki taraftaki uygulamayı da aynı sürüme güncelleyin.';

  @override
  String get errBadRequest =>
      'Cihaz isteği anlamadı. İki taraftaki uygulamayı da aynı sürüme güncelleyin.';

  @override
  String get errPermission =>
      'Cihaz bu işleme izin vermedi. Gerekli izni cihazda verip yeniden deneyin.';

  @override
  String get errNotFound =>
      'İstenen öğe cihazda bulunamadı; silinmiş ya da taşınmış olabilir. Listeyi yenileyin.';

  @override
  String get errConflict =>
      'İşlem başka bir işlemle çakıştı ya da aynı adla bir öğe var. Biraz bekleyip yeniden deneyin.';

  @override
  String get errUnavailable =>
      'Cihaz bu işlemi şu an yapamıyor. Biraz sonra yeniden deneyin.';

  @override
  String get errNoSession =>
      'PC\'de oturum açmış kullanıcı yok. Bu işlem için PC\'de bir kullanıcının oturum açması gerekiyor.';

  @override
  String get errInternal =>
      'Cihazda bir hata oluştu. Yeniden deneyin; sürerse cihazdaki uygulamayı yeniden başlatın.';

  @override
  String get errProtocol =>
      'Cihazın yanıtı anlaşılamadı. İki taraftaki uygulamayı da aynı sürüme güncelleyin.';

  @override
  String get clientNameHint =>
      'PC\'deki eşleşmiş cihazlar listesinde bu adla görünür.';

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
  String get filesSearchHint =>
      'Aranacak adı ya da bir parçasını yazın. Dosya içerikleri aranmaz.';

  @override
  String get filesSearching => 'Aranıyor… En çok 20 saniye sürer.';

  @override
  String get filesSearchNone => 'Eşleşen dosya ya da klasör yok';

  @override
  String get filesSearchNoneSoFar =>
      'Süre doldu, eşleşme bulunamadı. Bir klasöre girip orada arayın.';

  @override
  String get filesSearchMore =>
      'Arama sınıra ulaştı; başka eşleşmeler olabilir. Aramayı daraltın ya da bir klasöre girip orada arayın.';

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
    return '“$folder” içinde tek seferde listelenemeyecek kadar çok öğe var; hiçbir şey indirilmedi';
  }

  @override
  String transferFolderTooBig(String max) {
    return 'Klasörde $max dosyadan fazla var; alt klasörleri ayrı indirin';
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
      'PC\'de açık bir kullanıcı oturumu olmadığı için Geri Dönüşüm Kutusu kullanılamıyor. Öğeler geri alınamayacak biçimde silinecek.';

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
      'Klasörde çok fazla öğe var; yalnız ilk 10.000 öğe gösteriliyor.';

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
  String get transferRestarted => 'Dosya PC\'de değişmişti; baştan indirildi';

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
      'Masaüstü ve görev çubuğu kapanır; geri açmak için PC başında oturum gerekebilir. Kaydedilmemiş işler kaybolabilir.';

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
      'Geri, Ana ekran, Son uygulamalar ve ekranı kilitleme. Ekran içeriğini okumaz.';

  @override
  String get permAllFiles => 'Tüm dosyalara erişim';

  @override
  String get permAllFilesHint =>
      'Bilgisayardan telefondaki dosyaları gezme, indirme ve yükleme.';

  @override
  String get permNotificationPolicy => 'Rahatsız Etmeyin erişimi';

  @override
  String get permNotificationPolicyHint =>
      'Zil kipini bilgisayardan sessize alma.';

  @override
  String get permBatteryOptimization => 'Pil kısıtlamasından muaf';

  @override
  String get permBatteryOptimizationHint =>
      'Ekran kapalıyken de bağlantıların kopmaması için.';

  @override
  String get permNotifications => 'Bildirimler';

  @override
  String get permNotificationsHint =>
      'Ajan açıkken kalıcı bildirim ve Durdur düğmesi.';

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
      'Bu cihazda geri dönüşüm kutusu yok; öğeler geri alınamayacak biçimde silinecek.';

  @override
  String get filesPermanentNoBinBody =>
      'Öğeler geri alınamayacak biçimde silinecek.';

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
      'PC\'nin ekranını görüntüleyin ve fare ile klavyeyi uzaktan kullanın.';

  @override
  String get screenSecureDesktop =>
      'PC\'de güvenli masaüstü açık (UAC sorusu ya da kilit ekranı). Görmek ve kontrol etmek için yönetici onayı gerekli.';

  @override
  String get screenElevationNeeded => 'Yönetici kontrolü için onay gerekli';

  @override
  String get screenElevatedWindow =>
      'Öndeki pencere yönetici olarak çalışıyor; kontrol için onay gerekli.';

  @override
  String get screenElevate => 'Onay ver';

  @override
  String get adminMode => 'Yönetici Modu';

  @override
  String get adminModeHint =>
      'Korunan işlemler ve yönetici pencereleri için parolayla açılır';

  @override
  String get adminModeLocalHint =>
      'Bu ayarları ve eşleşmeleri değiştirmek için parolayla açılır';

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
    return '$id. kaydın içeriği değiştirilmiş.';
  }

  @override
  String auditProblemMissingOne(int id) {
    return '$id. kayıt silinmiş.';
  }

  @override
  String auditProblemMissing(int from, int to) {
    return '$from – $to arasındaki kayıtlar silinmiş.';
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
      'Uzaktan yapılan her işlem Yönetici Modu ister. Durum görüntüleme ve yayını bitirme serbest kalır.';

  @override
  String get strictModeRemote =>
      'Bu bilgisayarda sıkı mod açık. Devam etmek için Yönetici Modu gerekli.';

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
  String get remotePcSettingsHint =>
      'Değiştirmek için Yönetici Modu gerekir. Eşleşmiş cihazlar ve otomasyonlar Yönetici Modu açıkken görünür.';

  @override
  String get thisDeviceMark => 'Bu cihaz';

  @override
  String get revokeSelfBody =>
      'Bu cihaz bilgisayarı artık yönetemez ve bilgisayar listeden çıkar.';

  @override
  String get elevationIdle => 'Yönetici Modu süresi';

  @override
  String get elevationIdleHint => 'İşlem yapılmadan bu süre geçince kapanır';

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
      'PC\'de oturum açmış kullanıcının Windows parolasını girin. Parola saklanmaz.';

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
    return 'Çok fazla hatalı deneme. $minutes dk $seconds sn sonra yeniden deneyin.';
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
      'Uzaktan yönetici pencerelerini ve UAC sorularını kontrol etmeden önce istenir.';

  @override
  String get elevationMethodPassword => 'Windows parolası';

  @override
  String get elevationMethodPasswordHint =>
      'Kumandada, PC\'de oturum açmış kullanıcının parolası girilir';

  @override
  String get elevationMethodPrompt => 'PC\'de onay';

  @override
  String get elevationMethodPromptHint =>
      'PC\'nin başındaki kişi 60 saniye içinde \"Evet\" der';

  @override
  String settingSaveFailed(String error) {
    return 'Ayar kaydedilemedi: $error';
  }

  @override
  String get screenCaptureFailed =>
      'Klavye yakalanamadı; sistem kısayolları bu PC\'de kalır';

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
      'Karşı PC\'de izin kapalı. O PC\'de açın: Ayarlar → Bu PC\'ye erişim → Uzaktan Ctrl+Alt+Del.';

  @override
  String get errSasUnsupported =>
      'Karşı PC\'deki sürüm bunu desteklemiyor; o PC\'yi güncelleyin.';

  @override
  String get allowSas => 'Uzaktan Ctrl+Alt+Del';

  @override
  String get allowSasHint =>
      'Başka bir PC\'den gönderilebilir. Windows ilkesini değiştirir; kapatınca geri alınır';

  @override
  String get screenSelf => 'Bu PC\'nin kendi ekranı kontrol edilemez.';

  @override
  String get screenFullscreen => 'Tam ekran';

  @override
  String get screenExitFullscreen => 'Tam ekrandan çık';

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
      'Onay (Windows parolası ya da PC\'de onay) verilince PC\'deki \"ekran izleniyor\" göstergesi kapanır. PC\'de izin verilmiş olmalı.';

  @override
  String get screenErrIndicatorNotAllowed =>
      'PC göstergeyi gizlemeye izin vermiyor. PC\'de Ayarlar → Bu PC\'ye erişim bölümünden izin verilebilir.';

  @override
  String get screenIndicatorHidden => 'PC\'deki gösterge kapatıldı';

  @override
  String get allowHiddenIndicator =>
      'Yönetici bağlantısında göstergeyi gizleme';

  @override
  String get allowHiddenIndicatorHint =>
      '\"Ekran izleniyor\" göstergesi gizlenebilir; her bağlantı günlüğe yazılır';

  @override
  String get screenShareSection => 'Ekran paylaşımı';

  @override
  String get keepSharing => 'Ekran paylaşımını açık tut';

  @override
  String get keepSharingHint =>
      'Bir kez onaylarsınız; PC bağlanmadığında yakalama bekler. Ekran kaydı simgesi açık kalır.';

  @override
  String get autoConsent => 'Ekran kaydı onayını otomatik ver';

  @override
  String get autoConsentHint =>
      'PC ekranı istediğinde onay penceresine otomatik basılır. Erişilebilirlik izni gerekir.';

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
  String get sideMenuShow => 'Yan menüyü aç (Ctrl+B)';

  @override
  String get sideMenuHide => 'Yan menüyü kapat (Ctrl+B)';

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
  String get clientNameSubtitle => 'Bağlandığın cihazlarda bu adla görünürsün';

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
  String get downloadDirSubtitle => 'İnen dosyaların kaydedildiği yer';

  @override
  String get downloadDirDefault => 'İndirilenler';

  @override
  String get downloadDirReset => 'İndirilenler\'e kaydet';

  @override
  String get downloadDirResetAction => 'Geri al';

  @override
  String get fileSortTitle => 'Sıralama';

  @override
  String get fileSortSubtitle => 'Dosyalar bu sırayla açılır';

  @override
  String get autoReconnectTitle => 'Otomatik yeniden bağlan';

  @override
  String get autoReconnectSubtitle => 'Bağlantı koparsa kendiliğinden dener';

  @override
  String get discoveryTitle => 'Ağdaki cihazları bul';

  @override
  String get discoverySubtitle =>
      'Kapalıyken yalnız eklediğin adresler kullanılır';

  @override
  String get askMobileTitle => 'Mobil veride sor';

  @override
  String get askMobileSubtitle => 'Dosya aktarmadan önce onay ister';

  @override
  String get thisPcSection => 'Bu PC';

  @override
  String get thisPhoneSection => 'Bu telefon';

  @override
  String get addressTitle => 'Adres';

  @override
  String get addressSubtitle => 'Elle eklerken kullanılır';

  @override
  String get portTitle => 'Port';

  @override
  String get noNetwork => 'Ağ bağlantısı yok';

  @override
  String get mobileDataTitle => 'Mobil veri kullanılsın mı?';

  @override
  String get mobileDataBody =>
      'Bu ağ ölçülü görünüyor. Aktarım mobil verini kullanabilir.';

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
      'Kapattığınız yayının son görüntüsü silik görünür. Yalnız bellekte durur, uygulama kapanınca silinir.';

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
      'Bilgisayar ekranının altındaki Ctrl, Esc, F1 gibi tuşlar';

  @override
  String get showStatsTitle => 'Yayın bilgisini göster';

  @override
  String get showStatsSubtitle => 'Kare hızı ve gecikme';

  @override
  String get controlSection => 'Kontrol';

  @override
  String get releaseKeyTitle => 'Klavyeyi bırakma tuşu';

  @override
  String get releaseKeySubtitle => 'Yakalanan klavyeyi bu PC\'ye geri verir';

  @override
  String get releaseKeyValue => 'Sağ Ctrl';

  @override
  String get touchModeTitle => 'Dokunma şekli';

  @override
  String get touchModeSubtitle => 'PC ekranını kontrol ederken';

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
  String get addressNameHint => 'İsteğe bağlı; örneğin Ev ya da Tailscale';

  @override
  String get addressNew => 'Yeni adres';

  @override
  String get addressNewSubtitle =>
      'Bütün adresler birlikte denenir; elle eklenenler kendiliğinden silinmez';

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
  String get hiddenFilesSubtitle => 'Dosyalar bölümünde';

  @override
  String get removeDeviceSubtitle =>
      'Yeniden kullanmak için eşleştirmen gerekir';

  @override
  String get pairedControllers => 'Eşleşmiş kumandalar';

  @override
  String get newController => 'Yeni kumanda';

  @override
  String get newControllerHint => 'QR kodu ya da 6 haneli kodla';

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
  String get logExportHint => 'Yönetici onayı ister; dosya bu PC\'de kalır';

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
      'Günlük dışa aktarılamadı. Bu PC\'de yazılabilen bir klasör seçin; ağ sürücüsüne kaydedilemez.';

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
      'Yönetilecek cihazda Bu cihaz sayfasını açıp \"Yeni cihaz eşleştir\"e basın. QR kodu ve 6 haneli kod çıkar.';

  @override
  String get helpPairing2 =>
      'Kumanda olacak cihazda Cihazlar sayfasında \"Cihaz ekle\"yi seçin; telefonda QR kodunu tarayın ya da adresi, portu ve 6 haneli kodu girin.';

  @override
  String get helpPairing3 =>
      'İki ekranda çıkan doğrulama kodu aynıysa onaylayın. Farklıysa iptal edin: araya giren biri olabilir.';

  @override
  String get helpConnection => 'Bağlantı sorunları';

  @override
  String get helpConnection1 =>
      'Yönetilecek cihaz açık ve aynı ağda ya da VPN\'de olmalı. PC\'de ağ profilinin Özel olması gerekir: Windows Ayarları, Ağ ve İnternet.';

  @override
  String get helpConnection2 =>
      'Cihaz listede görünmüyorsa adresiyle ekleyin. Adres, o cihazda Ayarlar → Bağlantı bölümünde yazar; port 47800\'dür.';

  @override
  String get helpConnection3 =>
      'Ev dışında Tailscale gibi bir VPN kullanın ve VPN adresini Ayarlar → Cihazlar bölümünde ek adres olarak girin. Modemde port açmayın.';

  @override
  String get helpScreen => 'Ekran ve klavye';

  @override
  String get helpScreen1 =>
      'PC\'den PC\'ye bağlanırken görüntüye tıklayınca klavye karşı PC\'ye geçer. Geri almak için Sağ Ctrl\'ye tek başına basıp bırakın; Sağ Ctrl yoksa Ctrl+Alt+Shift+K.';

  @override
  String get helpScreen2 =>
      'Win+L ve Ctrl+Alt+Del her zaman önünüzdeki PC\'de çalışır. Karşı PC için ekranın üst çubuğundaki düğmeleri kullanın.';

  @override
  String get helpScreen3 =>
      'Kilit ekranı ya da yönetici penceresi açıkken görüntü gelmiyorsa \"Yönetici olarak bağlan\" seçeneğini kullanın.';

  @override
  String get helpFiles => 'Dosyalar';

  @override
  String get helpFiles1 =>
      'Dosyaları iki yönde aktarabilirsiniz. Aktarımlar sayfası bütün cihazlardaki aktarımları gösterir.';

  @override
  String get helpFiles2 =>
      'Bağlantı koparsa aktarım yeniden bağlanınca kaldığı yerden sürer. Mobil veride önce size sorulur.';

  @override
  String get helpFiles3 =>
      'Telefondaki dosyalar için o telefonda \"Tüm dosyalara erişim\" izni verilmelidir.';

  @override
  String get helpPermissions => 'Telefon izinleri';

  @override
  String get helpPermissions1 =>
      'Telefonu yönetmek için telefonda Ayarlar → Bu telefona erişim bölümünden uzaktan kontrolü açın.';

  @override
  String get helpPermissions2 =>
      'İzinler aynı bölümdedir. Erişilebilirlik izni geri, ana ekran ve kilitleme tuşları için gerekir; ekran içeriğini okumaz.';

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
  String get messagesPcHint => 'Eşleşmiş cihazlarla yazışma';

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
  String get callHint =>
      'Bilgisayardaki kişi kabul ederse başlar. Ses ve görüntü doğrudan iki cihaz arasında gider, kaydedilmez.';

  @override
  String get callReceive => 'Ses al';

  @override
  String get callReceiveHint =>
      'Bilgisayarın mikrofonu açılır; karşıdakini duyarsınız';

  @override
  String get callSend => 'Ses gönder';

  @override
  String get callSendHint => 'Mikrofonunuz açılır; sesiniz bilgisayarda çalar';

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
    return 'Mikrofonunuz açık; $name sizi duyuyor';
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
      'Bilgisayarda görüşme göstergesi açılamadığı için görüşme yapılmadı';

  @override
  String get callEndIndicatorLost =>
      'Bilgisayardaki görüşme göstergesi kapandığı için görüşme bitti';

  @override
  String get callEndNoApp =>
      'Bilgisayarda Uzaktan Kontrol uygulaması açılamadı';

  @override
  String get callEndAppClosed =>
      'Bilgisayardaki uygulama kapandığı için görüşme bitti';

  @override
  String get callEndMedia =>
      'Mikrofon ya da kamera açılamadı. Takılı olduğunu ve Windows ya da telefon ayarlarında izin verildiğini denetleyin.';

  @override
  String get callEndConnect =>
      'İki cihaz arasında bağlantı kurulamadı. Aynı ağda olduklarını denetleyin.';

  @override
  String get callEndConnection => 'Bağlantı koptuğu için görüşme bitti';

  @override
  String get callEndAdminMode => 'Yönetici Modu kapandığı için görüşme bitti';

  @override
  String get callEndOther => 'Görüşme bitti';

  @override
  String get callMicDenied =>
      'Ses göndermek için telefonda mikrofon izni verin ya da Ses gönder\'i kapatın';

  @override
  String callCooldown(int n) {
    return 'Az önce kabul edilmedi. $n saniye sonra yeniden isteyebilirsiniz.';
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
      'Bilgisayarın kamerası açılır; karşıdakini görürsünüz';

  @override
  String get callVideoReceive => 'Görüntü al';

  @override
  String get callVideoSend => 'Görüntü gönder';

  @override
  String get callVideoSendHint => 'Kameranız açılır; bilgisayarda görünürsünüz';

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
    return 'Kameranız açık; $name sizi görüyor';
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
    return 'Açılamadı: $media. Bağlı olduğunu ve başka uygulamada kullanılmadığını denetleyin.';
  }

  @override
  String get callCameraDenied =>
      'Görüntü göndermek için telefonda kamera izni verin ya da Görüntü gönder\'i kapatın';

  @override
  String get callCameraBusy =>
      'Kameranız şu an bilgisayara görüntü gönderiyor. Önce Bu cihaz → Telefonu kamera yap\'ı durdurun.';

  @override
  String get callCameraFailed => 'Kamera değiştirilemedi';

  @override
  String get cameraInCall =>
      'Kameranız şu an görüşmede kullanılıyor. Önce görüşmeyi bitirin ya da görüşmede kameranızı kapatın.';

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
    return '$title hâlâ açık; PC\'de yanıt bekliyor olabilir';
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
    return '$name PC\'nin listesinde yok; liste yenileniyor';
  }

  @override
  String get clipboardTitle => 'Pano';

  @override
  String clipboardAuto(String device) {
    return 'Panoyu eşitle: $device';
  }

  @override
  String get clipboardHintPhone =>
      'Bilgisayarda kopyaladığınız metin bu telefona gelir. Telefonda kopyaladığınız metin, bu uygulama açıkken ya da açtığınız anda bilgisayara gider.';

  @override
  String get clipboardHintPc =>
      'Bir cihazda kopyaladığınız metin öbürüne de kopyalanır.';

  @override
  String get clipboardHintToPhone =>
      'Bu PC\'de kopyaladığınız metin telefona da kopyalanır. Telefondan buraya gelmesi için telefondaki uygulamada bu PC eşleşmiş olmalıdır.';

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
    return 'Son: $time · Gizli işaretli içerik aktarılmadı';
  }

  @override
  String clipboardLastTooLarge(String time) {
    return 'Son: $time · Metin çok uzun, aktarılmadı (en çok 128 KB)';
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
      'Sürücüyü bilgisayardan kurun: bilgisayardaki Remote Control\'de Ayarlar → Bu PC\'ye erişim → Oyun kolu sürücüsü → Kur. Bitince bilgisayarı yeniden başlatıp buradan yeniden denetleyin.';

  @override
  String get padSetupGroup => 'Oyun kolu';

  @override
  String get padSetupTitle => 'Oyun kolu sürücüsü';

  @override
  String get padSetupHint =>
      'Telefonu oyun kolu olarak kullanmak için gerekir. Resmî adreslerinden indirilir ve kurulur.';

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
      'Kuruluyor… Bu sırada USB aygıtları kısa süre kopabilir.';

  @override
  String get padSetupConfirmTitle => 'Oyun kolu sürücüsü kurulsun mu?';

  @override
  String get padSetupConfirmBody =>
      'GitHub\'daki resmî sayfalarından iki program indirilir (yaklaşık 40 MB) ve kurulur:\n\n• usbip-win2 0.9.8.1 — sürücü (BSD-2-Clause)\n• VIIPER 0.10.1 — kol sunucusu (GPL-3.0)\n\nWindows yönetici onayı ister. Kurulurken USB aygıtları (klavye, fare, disk) kısa süre kopabilir; açık dosyalarınızı kaydedin. Sonunda bilgisayarı yeniden başlatmanız gerekir.\n\nSürücü Windows çekirdeğinde çalışır; hatalı bir sürüm mavi ekrana yol açabilir. Önce bir geri yükleme noktası oluşturmanız önerilir.';

  @override
  String get padSetupCancelled =>
      'Yönetici onayı verilmedi; hiçbir şey kurulmadı.';

  @override
  String get padSetupOffline =>
      'İndirilemedi. İnternet bağlantısını denetleyip yeniden deneyin.';

  @override
  String get padSetupUntrusted =>
      'İndirilen dosya güvenlik denetiminden geçmedi; kurulmadı.';

  @override
  String get padSetupInstallerFailed =>
      'Sürücünün kurulum programı hata verdi. Bilgisayarı yeniden başlatıp yeniden deneyin.';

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
      'Eşleşmiş bilgisayar yok. Önce Uzaktan Kontrol uygulamasında bilgisayarınızı eşleştirin.';

  @override
  String get sendTextEmpty => 'Gönderilecek metin yok.';

  @override
  String get sendTextTooLarge => 'Metin çok uzun (en çok 128 KB).';

  @override
  String get sendTextOther => 'Başka bilgisayar';

  @override
  String get sendTextOldAgent =>
      'Bilgisayardaki uygulama eski sürüm. Güncelleyip yeniden deneyin.';

  @override
  String get clipboardRemoteOff => 'Karşı cihazda Pano paylaşımı kapalı';

  @override
  String get allowClipboard => 'Pano paylaşımı';

  @override
  String get allowClipboardHint =>
      'Eşleşmiş cihazlar bu PC\'de kopyalanan metni alabilir ve panosuna metin yazabilir';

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
  String get mirrorSwitchHint =>
      'Yeni bildirimler Windows uyarısı olarak çıkar. Pencereyi kapatınca uygulama saatin yanında çalışmayı sürdürür';

  @override
  String get mirrorOffHint => 'Kapalıyken telefondan hiçbir bildirim alınmaz.';

  @override
  String get noNotifications => 'Telefonda açık bildirim yok';

  @override
  String get notificationsNoPermission =>
      'Telefonda bildirim paylaşımı kapalı. Telefondaki uygulamada Ayarlar → Bu telefona erişim → Bildirim paylaşımı\'nı açın ve istenen Android iznini verin.';

  @override
  String get notificationsUnsupported =>
      'Telefondaki uygulama bildirim paylaşımını desteklemiyor. Uygulamayı güncelleyin.';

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
      'Bunu isteyen eşleşmiş bilgisayarlar bu telefonun bildirimlerini görür ve kapatabilir. Mesaj ve banka bildirimlerinin içeriği de görünür';

  @override
  String get notificationAccessNeeded => 'Android bildirim erişimi gerekli';

  @override
  String get notificationAccessNeededHint =>
      'Açılan ekranda Uzaktan Kontrol\'e izin verin. Android \"Kısıtlanmış ayar\" derse uygulama bilgisi ekranındaki üç nokta menüsünden kısıtlı ayarlara izin verin';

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
      'PC\'yi yeniden başlatıp yeniden deneyin. VIIPER kullanıyorsanız usbip-win2\'nin de kurulu olduğundan emin olun. Sürerse sürücüyü kaldırıp yeniden kurun.';

  @override
  String get padDriverExposed =>
      'Kol sunucusu (VIIPER) ağdaki diğer cihazlara açık. PC\'de VIIPER\'ı kapatın; Remote Control onu yalnız bu PC\'ye açık olarak kendisi başlatır.';

  @override
  String get padDriverNoSession =>
      'PC\'de açık bir kullanıcı oturumu yok. PC\'de oturum açıp yeniden deneyin.';

  @override
  String get padUnsupported =>
      'Bu PC\'deki sürüm oyun kolunu desteklemiyor. PC\'deki uygulamayı güncelleyin.';

  @override
  String padLimit(int max) {
    return 'PC\'ye en çok $max kol bağlanabilir ve hepsi kullanılıyor. Başka bir telefonda kolu kapatın.';
  }

  @override
  String get padCheckAgain => 'Yeniden denetle';

  @override
  String get padProfiles => 'Hazır düzenler';

  @override
  String get padMine => 'Benim düzenlerim';

  @override
  String get padMineEmpty =>
      'Bir hazır düzeni kopyalayıp düğmelerin yerini, boyutunu ve hassasiyetini oyununuza göre değiştirebilirsiniz.';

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
  String get padRaceHint =>
      'Telefonu direksiyon gibi eğin; gaz ve fren kademeli';

  @override
  String get padShooter => 'Nişancı';

  @override
  String get padShooterHint => 'LT basılıyken telefonu çevirerek nişan alın';

  @override
  String get padFlight => 'Uçuş';

  @override
  String get padFlightHint =>
      'Eğerek yönlendirin; gaz kolu bırakınca yerinde kalır';

  @override
  String get padFight => 'Dövüş / klasik';

  @override
  String get padFightHint => 'Büyük yön tuşları ve altı büyük düğme';

  @override
  String get padVibration => 'Titreşim';

  @override
  String get padVibrationHint => 'Oyunun titreşimi telefonda hissedilir';

  @override
  String get padOnlineWarning =>
      'Çevrim içi oyunlar: bazı oyunların hile koruması sanal kolları reddeder ya da hesaba yaptırım uygulayabilir. Emin değilseniz çevrim içi oyunlarda kullanmayın.';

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
      'Bu telefonda gereken hareket algılayıcısı yok; dokunmatik çubuğu kullanın.';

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
  String get padButtonL3 => 'L3 (sol çubuğa basma)';

  @override
  String get padButtonR3 => 'R3 (sağ çubuğa basma)';

  @override
  String get padEditorPart => 'Düzenlenen parça';

  @override
  String padHiddenPart(String name) {
    return '$name (gizli)';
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
      'Kapalıyken yalnız LT basılıyken nişan alınır';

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
      'Ağ ya da bilgisayarda uygulama gerekmez; fare, klavye ve oyun kolu çalışır';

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
      'Windows girişi kabul etmedi. Kilit ekranında ve yönetici onayı sorusunda bu yol çalışmaz.';

  @override
  String get inputNotWorking => 'Çalışmıyor mu?';

  @override
  String get inputNetHint =>
      'Kilit ekranında ve yönetici olarak açılan pencerelerde Windows bu yolu kabul etmez. Telefon Bluetooth\'tan bağlanınca oralarda da çalışır.';

  @override
  String get btStarting => 'Bluetooth hazırlanıyor…';

  @override
  String get btUnsupported => 'Bu telefon Bluetooth klavye olamıyor';

  @override
  String get btUnsupportedHint =>
      'Telefonun üreticisi bu özelliği kapatmış; uygulama açamaz. Bilgisayarı Wi-Fi üzerinden yönetebilirsiniz: Cihazlar sayfasından bilgisayarı açın.';

  @override
  String get btPermission => 'Bluetooth izni gerekli';

  @override
  String get btPermissionHint =>
      'Telefonun bilgisayara klavye olarak bağlanabilmesi için “Yakındaki cihazlar” iznini verin. Konum istenmez.';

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
      'Telefonu klavye olarak kullanan başka bir uygulama açıksa kapatın, sonra yeniden deneyin.';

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
      'Bilgisayar açık, yakında ve Bluetooth\'u açık olmalı. Yine olmazsa aşağıdaki adımlarla yeniden ekleyin.';

  @override
  String get btRefused => 'Bilgisayar telefonu klavye olarak tanımıyor';

  @override
  String get btRefusedHint =>
      'Bilgisayara ulaşıldı ama bağlantıyı kabul etmedi. Eşleme büyük olasılıkla bu sayfa kapalıyken yapılmış. Aşağıdaki adımlarla eşlemeyi iki tarafta da silip bu sayfa açıkken yeniden ekleyin.';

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
  String get btAddOld =>
      'Eşleme bitene kadar bu sayfa açık kalmalı. Telefonun Bluetooth ayarından ya da sayfa kapalıyken eşlenen bilgisayar, telefonu klavye olarak tanımaz.';

  @override
  String get btAdd1 =>
      '1. Bilgisayar telefonla daha önce eşlendiyse o eşlemeyi iki tarafta da silin: Windows\'ta telefonu kaldırın, telefonda Bluetooth ayarlarından bilgisayarın eşlemesini kaldırın. Sonra bu sayfaya dönün.';

  @override
  String get btAdd2 => '2. Telefonu görünür yapın ve bu sayfada kalın.';

  @override
  String get btAdd3 =>
      '3. Windows\'ta Ayarlar → Bluetooth ve cihazlar → Cihaz ekle → Bluetooth yolunu açın ve bu telefonu seçin.';

  @override
  String get btAdd4 => '4. İki ekrandaki kod aynıysa iki tarafta da onaylayın.';

  @override
  String get btDiscoverable => 'Telefonu görünür yap';

  @override
  String get btSettings => 'Bluetooth ayarları';

  @override
  String get btSafety =>
      'Bu yol bilgisayardaki uygulamadan geçmez: uygulamanın izinleri ve cihaz listesi burada geçerli değildir. Erişimi kaldırmak için telefonu Windows\'un Bluetooth cihazlarından silin.';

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
      'Windows\'taki düzenle aynı olmalı; yoksa yanlış harf çıkar.';

  @override
  String get btLayoutTr => 'Türkçe Q';

  @override
  String get btLayoutUs => 'İngilizce (ABD)';

  @override
  String get btPadHint =>
      'Bazı oyunlar bu kolu görmez; Steam\'de Steam Input\'u açın. Oyun için önerilen yol, bilgisayarın sayfasındaki Wi-Fi koludur. Bluetooth kolunda titreşim yoktur.';

  @override
  String get btPadStopped => 'Bluetooth bağlantısı koptu.';

  @override
  String get viewerBlocked =>
      'Program ve betik dosyaları buradan açılmaz; yalnız indirilebilir.';

  @override
  String get viewerLoading => 'Dosya açılıyor…';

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
  String get shortcutName => 'Ad (isteğe bağlı)';

  @override
  String get shortcutKeysNote =>
      'Birleşim bilgisayarda öndeki pencereye gider. Yönetici olarak çalışan pencereler almaz; Ctrl + Alt + Delete gönderilemez.';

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
  String get pcAudioHint =>
      'Bilgisayarda çalan sesi bu telefondan dinleyin; önce bilgisayarda izin sorulur';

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
  String get allowAudioHint =>
      'Kapalıyken eşleşmiş bir cihaz bu PC\'nin sesini dinlemek isterse burada izin sorulur';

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
      'Ses kalitesi düşer; mobil veride saatte yaklaşık 170 MB kullanır, tam kalitede 700 MB';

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
      'Fotoğraflarınızı bilgisayara yedeklemek için fotoğraflara erişim izni gerekir. Telefondaki fotoğraflar değiştirilmez ve silinmez.';

  @override
  String get backupAllow => 'İzin ver';

  @override
  String get backupNoAccess =>
      'Fotoğraflara izin verilmedi. Telefonun Ayarlar bölümünden uygulamaya Fotoğraflar iznini verebilirsiniz';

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
    return 'Durduruldu; $n dosya yedeklendi';
  }

  @override
  String backupNoConnection(int n) {
    return 'Bilgisayara ulaşılamadı; $n dosya yedeklendi, kalanlar sonra sürer';
  }

  @override
  String get backupUnpaired =>
      'Bilgisayar eşleştirmeyi kaldırmış; yeniden eşleştirin';

  @override
  String get backupBadFolder =>
      'Bilgisayardaki klasöre yazılamıyor; başka klasör seçin';

  @override
  String photoBackedUp(String name) {
    return '$name, yedeklendi';
  }

  @override
  String get autoBackupTitle => 'Ev ağında kendiliğinden yedekle';

  @override
  String get autoBackupSubtitle =>
      'Bundan sonra çekilen fotoğraflar, telefon şu an bağlı olduğunuz Wi-Fi’dayken bilgisayara kopyalanır';

  @override
  String get autoBackupAllFolders => 'Diğer klasörler de';

  @override
  String get autoBackupAllFoldersSubtitle =>
      'Ekran görüntüleri, indirilen ve uygulamalardan gelen fotoğraflar';

  @override
  String get autoBackupAccess =>
      'Kendiliğinden yedek için bütün fotoğraflara izin verin';

  @override
  String get autoBackupWifi => 'Önce evinizdeki Wi-Fi’a bağlanın';

  @override
  String get autoBackupAway =>
      'Bilgisayar telefonla aynı ağda değil; evdeyken açın';

  @override
  String autoBackupLast(String when, int n) {
    return 'Son yedek $when: $n dosya';
  }

  @override
  String autoBackupUnfinished(String when) {
    return '$when tarihindeki yedek bitmedi; kalanlar sonra sürer';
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
      'Bilgisayardaki diskte yer kalmadı; başka klasör seçin ya da yer açın';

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
      'Uyarıların görünmesi için telefonun ayarlarından bildirimlere izin verin';

  @override
  String get pcAlertJob => 'İzlenen işlem bitince';

  @override
  String get pcAlertJobSubtitle =>
      'Uygulamalar → İşlemler’de zile dokunduğunuz işlemler';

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
      'Bildirimleri gören bilgisayar, mesajlara sizin adınıza yanıt verebilir ve bildirimin düğmelerine basabilir';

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
      'Bildirim değişmiş ya da kapanmış; gönderilmedi';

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
  String get sendFilesNoConnection => 'Bağlantı koptu; dosya gönderilemedi';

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
    return 'Son: $time · Görsel çok büyük, aktarılmadı (en çok 16 MB)';
  }

  @override
  String get clipboardImagesBoth => 'Görselleri de eşitle';

  @override
  String get findPhone => 'Telefonumu bul';

  @override
  String get findPhoneHint => 'Telefon sessizdeyken de yüksek sesle çalar';

  @override
  String get findPhoneRinging =>
      'Telefon çalıyor; kilidi açılınca ya da iki dakika sonra susar';

  @override
  String get findPhoneStart => 'Çaldır';

  @override
  String get findPhoneStop => 'Sustur';

  @override
  String get findPhoneOff =>
      'Telefonda kapalı. Telefondaki uygulamada Ayarlar → Bu telefona erişim bölümünden açın.';

  @override
  String get findPhoneAllowHint =>
      'Eşleşmiş bilgisayarlar bu telefonu sessizdeyken de çaldırabilir';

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
      'Cihaz bu ağda henüz görülmedi; bir kez bağlanınca kural çalışmaya başlar';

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
      'Cihazın ağda olduğu yerel ağdan anlaşılır; telefonda uygulamanın açık olması gerekmez. Telefonun Wi-Fi’si kapanırsa da ağdan çıkmış sayılır.';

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
      'Bilgisayar o saatte uykudaysa kural çalışmaz. Kapatma iki dakika önceden haber verir ve iptal edilebilir.';

  @override
  String get automationBatteryNote =>
      'Bilgisayar prizdeyken çalışmaz. Kapatma iki dakika önceden haber verir ve iptal edilebilir.';

  @override
  String get automationHistory => 'Kural geçmişi';

  @override
  String get automationHistoryHint => 'Son çalışan kurallar';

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
      'Ağ yokken eşleşmiş telefonlar Bluetooth\'tan bağlanabilir. Ekran, dosyalar ve ses yine Wi-Fi ister.';

  @override
  String get btPairHint =>
      'Bluetooth\'tan eşleşilecek. Bilgisayarda Uzaktan Kontrol\'ü açıp Cihaz ekle\'deki kodu yazın. Wi-Fi\'de yeniden eşleşmek gerekmez.';

  @override
  String get btTunnelFailed =>
      'Bluetooth\'tan ulaşılamadı. Bilgisayarda Uzaktan Kontrol 1.15.1 ya da yenisi kurulu olmalı ve Bluetooth açık olmalı.';

  @override
  String get btPadOnly =>
      'Bluetooth\'tayken oyun kolu, telefonun Bluetooth kolu olarak çalışır.';

  @override
  String get errNeedsNetwork =>
      'Bu işlem Bluetooth bağlantısında yapılamıyor. Wi-Fi\'ye bağlanıp yeniden deneyin.';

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
  String get linkSessionOnly =>
      'Seçim, cihazın bağlantısı kapanınca Otomatik\'e döner.';

  @override
  String get linkFellBack =>
      'Seçtiğiniz yola ulaşılamadı. Bağlantı yeniden Otomatik.';

  @override
  String get linkChooseFailed =>
      'Bu yoldan bağlanılamadı. Önceki bağlantı sürüyor.';

  @override
  String get linkStopsStream => 'Bluetooth\'a geçince ekran yayını durur.';

  @override
  String get linkSwitch => 'Geç';

  @override
  String get screenNoVideo =>
      'Bağlantı kuruldu ama görüntü gelmiyor. Bilgisayarın ekranı kapalı ya da kilitli olabilir, ya da Windows ekran yakalamaya izin vermiyordur. Ekranı açıp yeniden deneyin.';

  @override
  String get homeControlsTitle => 'Ana ekran kısayolları';

  @override
  String get homeControlsUse => 'Kısayollar bu bilgisayarı yönetsin';

  @override
  String get homeControlsSubtitle =>
      'Ana ekran aracı ve hızlı ayar düğmeleri: kilitle, sesi aç/kapat, fare, \"Çocuk kullanıyor\". Telefonun ana ekranından ve hızlı ayarlarından eklenir';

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
      'Telefon çalınca arayan görünür, zil buradan susturulur. Pencereyi kapatınca uygulama saatin yanında çalışmayı sürdürür';

  @override
  String get callShowNeedsPhone =>
      'Önce telefonda Ayarlar → Bu telefona erişim → Gelen aramaları paylaş açılmalı';

  @override
  String get callShare => 'Gelen aramaları paylaş';

  @override
  String get callShareHint =>
      'Arayanın adı eşleşmiş bilgisayarlarda görünür ve zil oradan susturulabilir. Bildirim paylaşımından bağımsızdır';

  @override
  String get sectionCamera => 'Kamera';

  @override
  String get cameraOverview => 'Telefonu bilgisayarın kamerası olarak kullanın';

  @override
  String get cameraHowTitle => 'Kamerayı telefonda başlatın';

  @override
  String get cameraHowSteps =>
      '1. Telefonda Uzaktan Kontrol\'ü açın.\n2. Bu cihaz sayfasında Telefonu kamera yap\'a dokunun.\n3. Bu bilgisayarı seçip Kamerayı başlat\'a dokunun.\n\nGörüntü burada kendiliğinden açılır.';

  @override
  String get cameraPrivacy =>
      'Kamerayı yalnız telefondan başlatabilirsiniz; bilgisayar açamaz.';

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
  String get cameraRotationHint =>
      'Görüntü yan ya da ters duruyorsa 90 derece çevirir';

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
  String get cameraEndError =>
      'Kamera bir sorun yüzünden kapandı. Yeniden başlatmayı deneyin.';

  @override
  String get cameraPhoneTitle => 'Telefonu kamera yap';

  @override
  String get cameraPhoneHint =>
      'Görüntü seçtiğiniz bilgisayarda açılır; ses gönderilmez';

  @override
  String get cameraTarget => 'Görecek bilgisayar';

  @override
  String get cameraNoPc =>
      'Eşleşmiş bilgisayar yok. Önce Bu cihaz sayfasından bir bilgisayar eşleştirin.';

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
      'Kamera izni olmadan başlatılamaz. İzni uygulama ayarlarından verebilirsiniz.';

  @override
  String get cameraOpenSettings => 'Ayarları aç';

  @override
  String get cameraStartFailed =>
      'Kamera başlatılamadı. Uygulamayı yeniden açıp deneyin.';

  @override
  String get cameraPowerHint =>
      'Uzun kullanımda telefon ısınır ve pili hızlı biter; şarjda tutun.';

  @override
  String get cameraEverywhere => 'Bütün uygulamalarda kullan';

  @override
  String get cameraEverywhereHint =>
      'Kamera açıkken Zoom, Teams ve tarayıcıda Remote Control Kamera adıyla görünür';

  @override
  String get cameraEverywhereOn =>
      'Görüşme uygulamasında Remote Control Kamera\'yı seçin';

  @override
  String get cameraEverywhereWindows11 =>
      'Windows 11 gerekir. Görüntü bu uygulamada açılır.';

  @override
  String get cameraEverywhereNotInstalled =>
      'Bu özellik kurulum programıyla gelir. Remote Control\'ü kurulum paketinden yeniden kurun.';

  @override
  String get cameraEverywhereDenied =>
      'Windows izin vermedi. Ayarlar > Gizlilik ve güvenlik > Kamera\'da masaüstü uygulamalarına izin verip anahtarı yeniden açın.';

  @override
  String get cameraEverywhereFailed =>
      'Kamera öteki uygulamalara açılamadı. Anahtarı kapatıp yeniden açın.';

  @override
  String get elevationAccountRequired =>
      'Bu bilgisayarda süre sınırı var. Yönetici Modu için bir Windows yönetici hesabının adı ve parolası gerekir.';

  @override
  String get elevationNotAdmin =>
      'Bu hesapla açılamaz. Süre sınırı olmayan bir Windows yönetici hesabı kullanın.';

  @override
  String get elevationAccountBody =>
      'Bu bilgisayarda süre sınırı var. Bilgisayardaki bir Windows yönetici hesabının adını ve parolasını girin. Parola saklanmaz.';

  @override
  String get elevationAccountLabel => 'Yönetici hesabının adı';

  @override
  String get sectionBalance => 'Dijital denge';

  @override
  String get overviewBalance => 'Bilgisayarda geçen süre ve günlük sınır';

  @override
  String get balanceHint =>
      'Oturum açık ve kilitsizken geçen süre sayılır. 5 dakika dokunulmaz ve ses çalmazsa sayaç durur.';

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
  String get balanceUsedToday => 'Bugün kullanılan';

  @override
  String get balanceCurrent => 'Şu an ekranda';

  @override
  String balanceLimitValue(String time) {
    return 'Günlük sınır: $time';
  }

  @override
  String balanceLeft(String time) {
    return '$time kaldı';
  }

  @override
  String get balanceOver => 'Süre doldu';

  @override
  String get balanceSkipped => 'Bugün uygulanmıyor';

  @override
  String get balanceActionWarn => 'Yalnız uyar';

  @override
  String get balanceActionLock => 'Kilitle';

  @override
  String get balanceActionLabel => 'Süre dolunca';

  @override
  String get balanceChange => 'Değiştir';

  @override
  String get balanceAdd => 'Sınır koy';

  @override
  String get balanceNoLimit => 'Günlük sınır yok';

  @override
  String get balanceAdminAccount => 'Bu bir yönetici hesabı';

  @override
  String get balanceNoOtherAdmin =>
      'Önce sınır konmayacak başka bir Windows yönetici hesabı gerekir';

  @override
  String get balanceSkipToday => 'Bugün uygulama';

  @override
  String get balanceSkipHint => 'Sınır yarın kendiliğinden geri gelir';

  @override
  String get balanceRemoveTitle => 'Sınırı kaldır';

  @override
  String get balanceRemove => 'Kaldır';

  @override
  String balanceRemoveConfirm(String name) {
    return '$name hesabının günlük sınırı kaldırılsın mı?';
  }

  @override
  String get balanceClockBehind => 'Bilgisayarın saati geri alınmış';

  @override
  String balanceClockBehindHint(String day) {
    return 'Sayaç $day gününde bekliyor. Saat doğruysa günü düzeltin; sayılan süre kaybolmaz.';
  }

  @override
  String get balanceAlign => 'Düzelt';

  @override
  String balanceDialogTitle(String name) {
    return '$name: günlük sınır';
  }

  @override
  String get balanceHoursLabel => 'Saat';

  @override
  String get balanceMinutesLabel => 'Dakika';

  @override
  String get balanceAdminWarning =>
      'Bu kişi Windows yöneticisi olduğu için sayacı durdurabilir. Sınırın işe yaraması için hesabını standart hesaba çevirin.';

  @override
  String balanceElevationNote(String admins) {
    return 'Sınır varken Yönetici Modu yalnız bir Windows yönetici hesabının parolasıyla açılır: $admins. Parolasını bildiğinizden emin olun.';
  }

  @override
  String get balanceSave => 'Kaydet';

  @override
  String balanceTrayLeft(String time) {
    return 'Kalan süre: $time';
  }

  @override
  String get balanceTrayOver => 'Bugünkü süre doldu';

  @override
  String get balanceTraySkipped => 'Süre sınırı bugün uygulanmıyor';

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
  String balanceAppsOf(String name) {
    return '$name: uygulamalar';
  }

  @override
  String get balanceUnderMinute => '1 dk\'dan az';

  @override
  String balanceMoreApps(int n) {
    return '$n uygulama daha';
  }

  @override
  String get balanceAddApp => 'Uygulamaya sınır koy';

  @override
  String get balanceAppHint => 'Süre yalnız uygulama öndeyken sayılır';

  @override
  String get balancePickApp => 'Uygulama seç';

  @override
  String get balancePick => 'Seç';

  @override
  String get balanceSearchApp => 'Uygulama ara';

  @override
  String get balanceNoApps => 'Uygulama bulunamadı';

  @override
  String get balanceAppLockHint =>
      'Ekran yalnız bu uygulama öndeyken kilitlenir. Kilidi açan kişinin uygulamayı kapatmak için 60 saniyesi olur.';

  @override
  String get balanceApplyAgain => 'Bugün yeniden uygula';

  @override
  String balanceAppRemoveConfirm(String name, String app) {
    return '$name hesabındaki $app sınırı kaldırılsın mı?';
  }

  @override
  String get balanceActionDim => 'Karart';

  @override
  String get balanceActionSleep => 'Uyut';

  @override
  String get balanceDimHint =>
      'Bütün ekranlar kararır. Programlar kapanmaz; bilgisayar oradan kapatılabilir ya da hesap değiştirilebilir.';

  @override
  String get balanceAppDimHint =>
      'Ekran yalnız bu uygulama öndeyken kararır. Başka uygulamaya geçilince açılır.';

  @override
  String get balanceSleepHint =>
      'Bilgisayar uyur. Uyandırılırsa 60 saniye sonra yeniden uyur.';

  @override
  String balanceAsking(String name) {
    return '$name ek süre istiyor';
  }

  @override
  String balanceAskingApp(String name, String app) {
    return '$name, $app için ek süre istiyor';
  }

  @override
  String get balanceAnswer => 'Yanıtla';

  @override
  String balanceGive(int n) {
    return '$n dakika ver';
  }

  @override
  String get balanceDeny => 'Reddet';

  @override
  String balanceExtra(String time) {
    return 'bugün $time ek süre';
  }

  @override
  String get balanceAskMore => 'Ek süre iste';

  @override
  String get balanceAskShort => 'İste';

  @override
  String get balanceAskMoreHint => 'İstek yöneticinin telefonuna gider';

  @override
  String get balanceAskSent => 'Ek süre istendi';

  @override
  String get balanceAskSentHint => 'Yanıt gelince bu bilgisayarda yazacak.';

  @override
  String get balanceAskFailed => 'Ek süre istenemedi';

  @override
  String get balanceAskOffer =>
      'Ek süre istenince bu telefona haber verilsin mi?';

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
  String get balanceNow => 'Şu an geçerli';

  @override
  String get balanceNowNone => 'Sınır uygulanmıyor';

  @override
  String balanceNowExempt(String name) {
    return '$name sınıra sayılmıyor';
  }

  @override
  String get balanceNowDayOff => 'Bugün sınır uygulanmıyor';

  @override
  String get balanceNowSkipped => 'Sınır bugünlük durduruldu';

  @override
  String balanceNowLimit(String state) {
    return 'Günlük sınır: $state';
  }

  @override
  String balanceNowAppLimit(String name, String state) {
    return '$name sınırı: $state';
  }

  @override
  String balanceHoursClosed(String time) {
    return 'Kullanım saati dışında, başlangıç $time';
  }

  @override
  String balanceHoursOpen(String time) {
    return 'Kullanım saati bitişi $time';
  }

  @override
  String get balanceNotCounted => 'Sınıra sayılmıyor';

  @override
  String get balanceOffDays => 'Sınırın uygulanmadığı günler';

  @override
  String balanceOffDaysValue(String days) {
    return '$days uygulanmaz';
  }

  @override
  String get balanceHoursTitle => 'Kullanım saatleri';

  @override
  String get balanceNoHours => 'Kullanım saati yok';

  @override
  String get balanceHoursHint =>
      'Bilgisayar yalnız seçtiğiniz saatlerde kullanılır';

  @override
  String balanceHoursDialog(String name) {
    return '$name: kullanım saatleri';
  }

  @override
  String get balanceHoursNote =>
      'Seçilen günlerde bilgisayar yalnız bu saatlerde kullanılır. Seçilmeyen gün serbesttir. Günlük sınır bu saatlerin içinde de geçerlidir.';

  @override
  String get balanceHoursActionLabel => 'Saat dolunca';

  @override
  String get balanceHoursRemove => 'Saatleri kaldır';

  @override
  String balanceHoursRemoveConfirm(String name) {
    return '$name için kullanım saatleri kaldırılsın mı?';
  }

  @override
  String get balanceFrom => 'Başlangıç';

  @override
  String get balanceTo => 'Bitiş';

  @override
  String get balanceOvernight => 'Bitiş ertesi gündür.';

  @override
  String get balanceWindowSame => 'Başlangıç ve bitiş aynı olamaz.';

  @override
  String get balanceWindowNoDay => 'En az bir gün seçin.';

  @override
  String get balanceWindowAdd => 'Saat aralığı ekle';

  @override
  String get balanceWindowRemove => 'Saat aralığını sil';

  @override
  String get balanceExemptAdd => 'Sınıra sayılmayan uygulama';

  @override
  String get balanceExemptHint =>
      'Bu uygulama öndeyken süre sayılmaz, sınır uygulanmaz';

  @override
  String get balanceExemptRemove => 'Çıkar';

  @override
  String get auditBalanceHours => 'Kullanım saatleri değiştirildi';

  @override
  String get auditBalanceExempt => 'Sınıra sayılmayan uygulama değiştirildi';

  @override
  String get screenAdminConnectOff =>
      'Bilgisayarda izin kapalı: \"ekran izleniyor\" yazısı Yönetici Modu açıkken de görünür. İzin bilgisayarda verilir: Ayarlar → Bu PC\'ye erişim.';

  @override
  String get screenStartWithIndicator => 'Göstergeyle başlat';

  @override
  String get adminModeIsOn => 'Yönetici Modu açık';

  @override
  String get balanceShared => 'Ortak hesap';

  @override
  String get balanceSharedHint =>
      'Bu hesabı çocuklar da kullanıyor. Süre dolunca ekran kararır, parolayla açılır';

  @override
  String get balanceSharedParent =>
      'Süre dolunca ekran kararır, ebeveyn parolasıyla açılır';

  @override
  String balanceSharedAccount(String account) {
    return 'Süre dolunca ekran kararır, $account hesabının Windows parolasıyla açılır';
  }

  @override
  String balanceShareTitle(String name) {
    return '$name: ortak hesap';
  }

  @override
  String get balanceShareBody =>
      'Süre dolunca bütün ekranlar kararır ve parola sorulur. Parolayı yazınca ne kadar açık kalacağını seçersiniz. Parolayı bildiğinizden emin olmak için bir kez girin; saklanmaz.';

  @override
  String get balanceShareTurnOn => 'Aç';

  @override
  String get balanceShareFirst => 'Önce ortak hesap yapın';

  @override
  String balanceShareFirstBody(String name) {
    return '$name bu bilgisayarın tek yönetici hesabı. Sınır dolunca kilidi açacak başka hesap olmadığından sınır konamıyor.\n\nHesabı ortak yaparsanız süre dolunca ekran kararır ve parola sorar. Parolayı siz yazar, devam edersiniz.';
  }

  @override
  String get balanceShareMake => 'Ortak hesap yap';

  @override
  String get balanceNowParent => 'Ebeveyn kullanıyor, süre sayılmıyor';

  @override
  String get balanceParentTitle => 'Ebeveyn parolası';

  @override
  String get balanceParentNone => 'Ebeveyn parolası yok';

  @override
  String get balanceParentNoneHint =>
      'Koyarsanız kararan ekran Windows parolası yerine bu parolayla açılır';

  @override
  String balanceParentNoneAccount(String account) {
    return 'Kararan ekranı $account hesabının Windows parolası açar. Ayrı bir parola koyabilirsiniz';
  }

  @override
  String get balanceParentIsSet => 'Ebeveyn parolası açık';

  @override
  String get balanceParentIsSetHint => 'Kararan ekranı yalnız bu parola açar';

  @override
  String get balanceParentSet => 'Koy';

  @override
  String get balanceParentRemove => 'Ebeveyn parolasını kaldır';

  @override
  String get balanceParentRemoveHint => 'Ekranı yeniden Windows parolası açar';

  @override
  String get balanceParentRemote => 'Unutulursa yalnız telefondan sıfırlansın';

  @override
  String get balanceParentRemoteHint =>
      'Windows parolasını öğrenen biri bu bilgisayardan ebeveyn parolasını değiştiremez. Telefonu da kaybederseniz parola sıfırlanamaz.';

  @override
  String get balanceParentRemoteOn => 'Sıfırlamayı telefonla sınırla';

  @override
  String get balanceParentRemoteOff => 'Bilgisayardan sıfırlamaya izin ver';

  @override
  String get balanceParentSetTitle => 'Ebeveyn parolası koy';

  @override
  String get balanceParentChangeTitle => 'Ebeveyn parolasını değiştir';

  @override
  String get balanceParentCurrent => 'Şu anki ebeveyn parolası';

  @override
  String get balanceParentNew => 'Yeni ebeveyn parolası';

  @override
  String get balanceParentRepeat => 'Yeni parola, yeniden';

  @override
  String get balanceParentShort => 'En az 4 karakter yazın';

  @override
  String get balanceParentDiffer => 'İki parola aynı değil';

  @override
  String get balanceParentForgot => 'Parolayı unuttum';

  @override
  String get balanceParentForgotBody =>
      'Bir Windows yönetici hesabıyla sıfırlanır. Eşleşmiş telefonlara haber verilir.';

  @override
  String get balanceParentForgotRemote =>
      'Unuttuysanız eşleşmiş telefondan sıfırlayın.';

  @override
  String get balanceParentProof =>
      'Bir Windows yönetici hesabının adını ve parolasını girin. Parola saklanmaz.';

  @override
  String get elevationParentBody =>
      'Bu bilgisayarda süre sınırı var. Ebeveyn parolasını girin. Parola saklanmaz.';

  @override
  String get elevationParentLabel => 'Ebeveyn parolası';

  @override
  String get elevationUseAccount => 'Windows hesabıyla aç';

  @override
  String get elevationUseParent => 'Ebeveyn parolasıyla aç';

  @override
  String get elevationBlank =>
      'Bu Windows hesabının parolası yok. Windows\'ta parola koyun ya da ebeveyn parolası kullanın.';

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
  String get auditBalanceUnlock => 'Kararan ekranda parola girildi';

  @override
  String get auditBalanceShadeClosed => 'Kararan ekran kapatıldı';

  @override
  String get auditByParent => 'Ebeveyn parolası';

  @override
  String get auditWhyBlank => 'Windows hesabının parolası yok';

  @override
  String get balanceSharedAdminWarning =>
      'Çocuk bu hesaptayken Windows yöneticisi sayılır ve sayacı durdurabilir. En sağlamı ona ayrı bir standart hesap açmaktır.';

  @override
  String get balanceParentNoPhone =>
      'Önce bir telefon eşleştirin; yoksa unutulan parola hiç sıfırlanamaz.';

  @override
  String get balanceChildOnly => 'Benim sürem sayılmasın';

  @override
  String get balanceChildOnlyHint =>
      'Süre yalnız \"Şimdi çocuk kullanıyor\" açıkken işler. Bilgisayarı çocuğa verirken açmayı unutursanız sınırlar uygulanmaz';

  @override
  String get balanceChild => 'Şimdi çocuk kullanıyor';

  @override
  String get balanceChildOnHint => 'Süre işliyor. Kapatmak parola ister';

  @override
  String get balanceChildOffHint =>
      'Süre işlemiyor, sınırlar uygulanmıyor. Açınca bu bilgisayardaki Yönetici Modu da kapanır';

  @override
  String get balanceChildStarted => 'Çocuk kullanıyor';

  @override
  String get balanceChildStartedHint =>
      'Süre işlemeye başladı. Kapatmak parola ister';

  @override
  String get balanceChildFailed => 'Açılamadı';

  @override
  String get auditBalanceChildOnly => 'Sürenin kime işlediğini değiştirme';

  @override
  String get auditBalanceChildOn => 'Çocuk kullanıyor';

  @override
  String get auditBalanceChildOff => 'Ebeveyn kullanıyor';

  @override
  String get balanceDaysSame => 'Her gün aynı';

  @override
  String get balanceDaysWeek => 'Hafta içi ve hafta sonu';

  @override
  String get balanceDaysEach => 'Her güne ayrı';

  @override
  String get balanceDaysSchool => 'Hafta içi';

  @override
  String get balanceDaysWeekend => 'Hafta sonu';

  @override
  String get balanceDayFree => 'Sınır yok';

  @override
  String get balanceDaysNone => 'En az bir güne süre verin';

  @override
  String get balanceSchoolNight => 'Okul gecesi düzenini doldur';

  @override
  String get balanceSchoolNightHint =>
      'Pazardan perşembeye 20:30\'da, cuma ve cumartesi 22:00\'de biter. Saatleri sonra değiştirebilirsiniz';

  @override
  String get balanceHolidays => 'Tatiller';

  @override
  String get balanceHolidayAdd => 'Tatil ekle';

  @override
  String get balanceHolidayPick => 'Tatilin ilk ve son günü';

  @override
  String get balanceHolidayHint =>
      'Tatil günlerinde cumartesinin süresi ve saatleri geçer. Tatilden önceki gün cuma, okuldan önceki son gün pazar gibi sayılır. Bütün hesaplara uygulanır';

  @override
  String balanceHolidayLong(int days) {
    return 'Bir tatil en çok $days gün olabilir';
  }

  @override
  String get balanceHolidayOverlap => 'Bu günler başka bir tatille çakışıyor';

  @override
  String get auditBalanceHolidays => 'Tatilleri değiştirme';

  @override
  String get balanceKids => 'Çocuklar';

  @override
  String get balanceKidsHint =>
      'Her çocuğun süresi, sınırları ve kullanımı ayrı tutulur. Aynı Windows hesabını kullanabilirler';

  @override
  String get balanceKidAdd => 'Çocuk ekle';

  @override
  String get balanceKidAddShort => 'Ekle';

  @override
  String get balanceKidEdit => 'Adı ve yaşı';

  @override
  String get balanceKidName => 'Çocuğun adı';

  @override
  String get balanceKidAge => 'Yaş aralığı (isteğe bağlı)';

  @override
  String get balanceKidNoAge => 'Yaş aralığı seçilmedi';

  @override
  String balanceKidAgeValue(String age) {
    return '$age yaş';
  }

  @override
  String get balanceKidWho => 'Kim kullanıyor?';

  @override
  String balanceKidOf(String account) {
    return '$account hesabını kullanan çocuk';
  }

  @override
  String get balanceKidNone => 'Çocuk değil';

  @override
  String get balanceKidUser => 'Hesabı kullanan çocuk';

  @override
  String balanceKidUserHint(String name) {
    return '$name. Süre onun profiline yazılır ve onun sınırları uygulanır';
  }

  @override
  String get balanceKidUserNone =>
      'Seçilmedi. Hesabın kendi sınırları uygulanır';

  @override
  String get balanceKidLimitNote =>
      'Sınır, bu çocuğun seçildiği hesapta uygulanır. Ortak hesapta ya da ebeveyn şifresi konduysa kararan ekran şifreyle açılır';

  @override
  String get balanceKidRemoveTitle => 'Profili sil';

  @override
  String get balanceKidRemove => 'Sil';

  @override
  String balanceKidRemoveConfirm(String name) {
    return '$name profili silinsin mi?';
  }

  @override
  String get balanceKidRemoveBody =>
      'Sınırları ve kullanım kaydı da silinir. Bağlı hesapta bu çocuğun sınırları artık uygulanmaz';

  @override
  String get balancePreset => 'Önerilen ayarlar';

  @override
  String get balancePresetHint =>
      'Yaşına göre süre ve saat; sonra değiştirebilirsiniz';

  @override
  String get balancePresetShow => 'Göster';

  @override
  String get balancePresetApply => 'Uygula';

  @override
  String balancePresetTitle(String age) {
    return '$age yaş için öneri';
  }

  @override
  String balancePresetSchool(String time) {
    return 'Hafta içi günde $time';
  }

  @override
  String balancePresetFree(String time) {
    return 'Hafta sonu günde $time';
  }

  @override
  String get balancePresetNote =>
      'Bu bir başlangıç önerisidir, resmî kural değildir. Şimdiki günlük süre ve kullanım saatleri bunlarla değişir; uygulama sınırları kalır.';

  @override
  String get auditBalanceKidSave => 'Çocuk profili kaydedildi';

  @override
  String get auditBalanceKidRemove => 'Çocuk profili silindi';

  @override
  String get auditBalanceProfile => 'Hesabı kullanan çocuk değişti';

  @override
  String get childTitle => 'Sürem ve kurallarım';

  @override
  String get childNobody => 'Bilgisayarda oturum açık değil';

  @override
  String get childNoLimit => 'Süre sınırı yok';

  @override
  String childUsed(String time) {
    return 'Bugün $time kullanıldı';
  }

  @override
  String get childRules => 'Kurallar';

  @override
  String get childComputer => 'Bilgisayarın süresi';

  @override
  String get childToday => 'Bugün kullanılanlar';

  @override
  String childThen(String what) {
    return 'Süre dolunca: $what';
  }

  @override
  String get childThenWarn => 'yalnız uyarı çıkar';

  @override
  String get childThenLock => 'ekran kilitlenir';

  @override
  String get childThenDim => 'ekran kararır';

  @override
  String get childThenSleep => 'bilgisayar uyur';

  @override
  String get childWhyHours =>
      'Şimdi kullanım saati değil. Ekran bu yüzden kararabilir ya da kilitlenebilir.';

  @override
  String get childWhyLimit =>
      'Bugünkü süre bitti. Ekran bu yüzden kararabilir ya da kilitlenebilir. Yarın yeniden başlar.';

  @override
  String childWhyApp(String app) {
    return '$app için bugünkü süre bitti. Başka uygulamalar açık kalır.';
  }

  @override
  String get childSeen => 'Ne görülüyor?';

  @override
  String get childSeenApps => 'Hangi uygulama ne kadar açık kaldı';

  @override
  String get childSeenAppsHint =>
      'Uygulamanın adı ve süresi bu bilgisayarda 90 gün tutulur. Ebeveyn telefonundan gün gün ve haftalık özet olarak görebilir. İnternetteki bir sunucuya gönderilmez';

  @override
  String get childSeenLog => 'Süre ve kural değişiklikleri';

  @override
  String get childSeenLogHint =>
      'Sürenin dolması, ek süre isteği ve değişen kurallar 180 gün tutulur';

  @override
  String get childSeenPhone => 'Eşleşmiş telefonun yapabildikleri';

  @override
  String get childSeenPhoneHint =>
      'Bilgisayarın ekranını, açık pencerelerini ve dosyalarını açabilir. Ekran izlenirken üstte bir yazı çıkar; ebeveyn ayardan gizlemeye izin verdiyse çıkmayabilir. Ekranı videoya da kaydedebilir; kaydederken yazı her zaman çıkar';

  @override
  String get childUnseen => 'Dijital dengenin kaydetmedikleri';

  @override
  String get childUnseenHint =>
      'Mesajların, yazdıkların, pencere başlıkları ve girdiğin sayfalar';

  @override
  String get balancePrivate => 'Öteki hesaplar';

  @override
  String get balancePrivateHint =>
      'Kullanımları ve kuralları yalnız Yönetici Modu açıkken görünür';

  @override
  String get balancePrivateShow => 'Göster';

  @override
  String get protectTitle => 'Koruma';

  @override
  String protectCount(int count) {
    return '$count açık kapı var';
  }

  @override
  String get protectHint =>
      'Süre sınırı çocuğun bilgisayarı bozmadan aşamayacağı kadar sağlamdır, kırılmaz değildir. Aşağıdaki adımları siz uygularsınız; uygulama Windows ayarlarını değiştirmez.';

  @override
  String get protectDoors => 'Açık kapılar';

  @override
  String get protectNoDoors => 'Bilinen açık kapı yok';

  @override
  String get protectNoDoorsHint => 'Hesaplar ve Windows izin ayarı denetlendi';

  @override
  String protectDoorAdmin(String account) {
    return '$account hesabı Windows yöneticisi';
  }

  @override
  String get protectDoorAdminHint =>
      'Bu hesabı kullanan çocuk hizmeti durdurabilir. Hesabı standart yapın';

  @override
  String get protectDoorUac => 'Windows izni şifre sormuyor';

  @override
  String get protectDoorUacHint =>
      'Yönetici penceresinde \"Evet\" demek yetiyor. Aşağıdaki adımla şifre sordurabilirsiniz';

  @override
  String protectDoorUnlimited(String account) {
    return '$account hesabında sınır yok';
  }

  @override
  String get protectDoorUnlimitedHint =>
      'Çocuk bu hesabı açabiliyorsa sınır uygulanmaz. Sınır koyun ya da hesabın parolasını paylaşmayın';

  @override
  String get protectSteps => 'Daha sağlam yapmak için';

  @override
  String get protectAccount => 'Çocuğa ayrı standart hesap (en sağlamı)';

  @override
  String get protectAccountSteps =>
      '1. Windows Ayarlar → Hesaplar → Diğer kullanıcılar → Hesap ekle.\n2. Hesap türü \"Standart kullanıcı\" kalsın.\n3. Kendi hesabınızda güçlü bir parola olsun; çocukla paylaşmayın.\n4. Bu sayfaya dönüp yeni hesaba sınır koyun ya da çocuğun profilini seçin.';

  @override
  String get protectUac => 'Windows izni şifre sorsun';

  @override
  String get protectUacSteps =>
      'Ortak hesapta önemlidir. Hesabınızın parolası yoksa önce parola koyun; yoksa bu adım işe yaramaz.\n1. Başlat\'a \"cmd\" yazın, \"Yönetici olarak çalıştır\"ı seçin.\n2. Şu satırı yapıştırın:\nreg add HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\System /v ConsentPromptBehaviorAdmin /t REG_DWORD /d 1 /f\nGeri almak için sondaki 1 yerine 5 yazın.';

  @override
  String get protectPhone => 'Çocuğun telefonunu eşleştirmeyin';

  @override
  String get protectPhoneSteps =>
      'Eşleşmiş telefon bu bilgisayarın herkesin kullanımını görür ve uzaktan yönetir. Çocuğun telefonu eşleşmişse Ayarlar → Cihazlar\'dan kaldırın. Kendi telefonunuzda ekran kilidi olsun.';

  @override
  String get protectSafe => 'Güvenli Mod ve başka sistemle açma';

  @override
  String get protectSafeSteps =>
      'Güvenli Mod\'da ya da USB\'den açılan başka bir sistemde sınır büyük olasılıkla çalışmaz; denenmedi ve bildirimi de gelmez. Çocuk buraya Windows\'un kurtarma menüsünden ulaşabilir.\n1. Windows Ayarlar → Gizlilik ve güvenlik → Cihaz şifrelemesi (ya da BitLocker) açık olsun ve kurtarma anahtarını kendinize saklayın.\n2. Bilgisayarın BIOS/UEFI ayarına parola koymak USB\'den açmayı zorlaştırır. Parolayı unutmayın; kurtarması zordur.';

  @override
  String get protectAlerts =>
      'Hizmet 3 dakikadan uzun kapalı kalırsa ya da yeni bir Windows hesabı açılırsa telefonunuza bildirim gelir. Bilgisayarın kapalı ya da uykuda olduğu süre sayılmaz.';

  @override
  String get auditBalanceOff => 'Süre sınırı hizmeti kapalıydı';

  @override
  String get auditBalanceNewAccount => 'Sınırsız yeni hesap';

  @override
  String get quickTitle => 'Telefondan hızlı işlemler';

  @override
  String get quickFinger => 'Parmak iziyle onayla';

  @override
  String get quickFingerHint =>
      'Ara ver, devam et ve süre ver için şifre yerine bu telefonun parmak izi ya da ekran kilidi sorulur. Çocuğunuzun parmak izi bu telefonda kayıtlıysa açmayın';

  @override
  String get quickPause => 'Ara ver';

  @override
  String get quickPauseShort => 'Ara ver';

  @override
  String get quickPauseHint =>
      'Ekran hemen kararır, süre işlemez. Siz devam ettirince ya da gece yarısı biter';

  @override
  String get quickPaused => 'Ara verildi';

  @override
  String get quickPausedHint => 'Ekran kararık, süre işlemiyor';

  @override
  String get quickResume => 'Devam et';

  @override
  String get quickGive => 'Süre ver';

  @override
  String get quickGiveShort => 'Süre ver';

  @override
  String get quickGiveHint => 'İstek beklemeden bugüne ek süre';

  @override
  String quickPauseTitle(String name) {
    return '$name: ara ver';
  }

  @override
  String quickResumeTitle(String name) {
    return '$name: devam et';
  }

  @override
  String quickGiveTitle(String name) {
    return '$name: süre ver';
  }

  @override
  String get quickConfirm => 'Onayla';

  @override
  String get quickUsePassword => 'Şifre kullan';

  @override
  String get balanceNowPaused => 'Ara verildi, süre sayılmıyor';

  @override
  String get auditBalanceQuick => 'Telefondan hızlı işlem';

  @override
  String get auditBalanceQuickKey => 'Hızlı işlem onayı değişti';

  @override
  String get gateTitle => 'İzinli ve engelli uygulamalar';

  @override
  String gateHint(String name) {
    return '$name hesabında kapalı bir uygulama öne gelince ekran kararır; öteki uygulamaya geçince açılır. Web siteleri bundan etkilenmez.';
  }

  @override
  String get gateAllOpen => 'Bütün uygulamalar açık';

  @override
  String gateOnlyAllowed(int n) {
    return 'Yalnız izinliler açık ($n)';
  }

  @override
  String gateBlockedCount(int n) {
    return '$n engelli';
  }

  @override
  String get gateAllowOnly => 'Yalnız izin verdiklerim açılır';

  @override
  String get gateAllowOnlyHint =>
      'Listede olmayan uygulama açılmaz. Masaüstü, Dosya Gezgini, Ayarlar ve Windows\'un kendi araçları açık kalır';

  @override
  String get gateAllowed => 'İzinli';

  @override
  String get gateBlocked => 'Engelli';

  @override
  String get gateAddAllowed => 'Uygulamaya izin ver';

  @override
  String get gateAddAllowedHint => 'Süre sınırı yine geçerlidir';

  @override
  String get gateAddBlocked => 'Uygulama engelle';

  @override
  String get gateAddBlockedHint => 'Süre kalsa da açılmaz';

  @override
  String get gateToday => 'Bugün kullanılan, listede olmayanlar';

  @override
  String get gateAllow => 'İzin ver';

  @override
  String get gateBlock => 'Engelle';

  @override
  String balanceNowBlocked(String app) {
    return '$app bu hesapta kapalı';
  }

  @override
  String get childGateAllow => 'Yalnız bu uygulamalar açılır';

  @override
  String get childGateNone => 'Henüz izin verilen uygulama yok';

  @override
  String get childGateBlock => 'Kapalı uygulamalar';

  @override
  String get auditBalanceGate => 'İzinli ve engelli uygulamalar değişti';

  @override
  String get gateOpen => 'Bütün uygulamalar açılır';

  @override
  String get gateOpenHint => 'Yalnız engelledikleriniz kapalıdır';

  @override
  String get gateNew => 'Yeni uygulama izin ister';

  @override
  String get gateNewHint =>
      'Şu an yüklü olanlar açılır. Sonradan gelen uygulama siz izin verince açılır; çocuk kararan ekrandan izin ister, istek telefonunuza gelir';

  @override
  String get gateSuggested => 'Bu yaş için önerilir';

  @override
  String get gateNewAsks => 'Yeni uygulama izin ister';

  @override
  String gateAsking(String name, String app) {
    return '$name, $app için izin istiyor';
  }

  @override
  String get gateAskingHint =>
      'İzin verirseniz açılır, vermezseniz engellilere girer';

  @override
  String get gateDeny => 'Engelle';

  @override
  String get childGateNew => 'Yeni bir uygulama ebeveynin izin verince açılır';

  @override
  String get childGateAsked => 'İzin istendi, yanıt bekleniyor';

  @override
  String get auditBalanceAppAnswer => 'Uygulama izni isteği yanıtlandı';

  @override
  String get categoryTitle => 'Uygulama kategorileri';

  @override
  String get categoryNavHint => 'Oyun, video, sohbet, ders';

  @override
  String get categoryHint =>
      'Kategoriye konan süre, o kategorideki bütün uygulamalarda ortaktır. Kategoriler tahmin edilir; yanlışsa uygulamaya dokunup düzeltin. Bütün hesaplar için geçerlidir. Tarayıcıda açılan oyun ve videolar tarayıcının süresine sayılır.';

  @override
  String get categoryGame => 'Oyunlar';

  @override
  String get categoryVideo => 'Video';

  @override
  String get categoryChat => 'Sohbet';

  @override
  String get categoryStudy => 'Ders';

  @override
  String get categoryNone => 'Kategorisiz';

  @override
  String get categoryAuto => 'Kendiliğinden seçilsin';

  @override
  String get categoryManual => 'Elle seçildi';

  @override
  String get categoryAdd => 'Başka bir uygulama';

  @override
  String get categoryLimit => 'Kategoriye sınır koy';

  @override
  String get categoryLimitHint => 'Örneğin bütün oyunlara ortak süre';

  @override
  String get categoryShared => 'Ortak süre';

  @override
  String get auditBalanceCategory => 'Uygulamanın kategorisi değiştirildi';

  @override
  String get homeworkTitle => 'Ödev saati';

  @override
  String get homeworkHint =>
      'Seçtiğiniz saatlerde yalnız ders uygulamaları açılır';

  @override
  String homeworkDialog(String name) {
    return '$name: ödev saati';
  }

  @override
  String get homeworkNote =>
      'Bu saatlerde yalnız kategorisi Ders olan uygulamalar, Dosya Gezgini ve Ayarlar açılır; kalanı kararır. Ödev için tarayıcı gerekiyorsa Uygulama kategorileri sayfasında tarayıcıyı Ders yapın.';

  @override
  String get homeworkRemove => 'Ödev saatini kaldır';

  @override
  String homeworkOn(String when) {
    return 'Şu an ödev saati, bitiş $when';
  }

  @override
  String get childHomework => 'Bu saatlerde yalnız ders uygulamaları açılır';

  @override
  String balanceNowHomework(String app) {
    return 'Ödev saati: $app kapalı';
  }

  @override
  String get auditBalanceHomework => 'Ödev saati değiştirildi';

  @override
  String get weekNav => 'Haftalık özet';

  @override
  String weekTitle(String name) {
    return '$name: haftalık özet';
  }

  @override
  String get weekOlder => 'Önceki hafta';

  @override
  String get weekNewer => 'Sonraki hafta';

  @override
  String get weekTotal => 'Toplam';

  @override
  String get weekAverage => 'Günde ortalama';

  @override
  String get weekPrevious => 'Önceki yedi gün';

  @override
  String get weekExtra => 'Verilen ek süre';

  @override
  String weekOff(String time) {
    return 'Kayıt eksik: hizmet $time kapalıydı';
  }

  @override
  String get weekOffHint =>
      'Bilgisayar açıkken Uzaktan Kontrol hizmeti çalışmadı. O sıradaki kullanım bu özette yok';

  @override
  String get weekDays => 'Günler';

  @override
  String weekDayExtra(String time) {
    return '$time ek süre';
  }

  @override
  String weekDayOff(String time) {
    return '$time kayıt yok';
  }

  @override
  String get weekCategories => 'Kategoriler';

  @override
  String get weekApps => 'En çok kullanılanlar';

  @override
  String get breaksTitle => 'Mola ve göz dinlendirme';

  @override
  String get breaksHint =>
      'Uzun süre ekran başında kalınca hatırlatma ya da zorunlu mola';

  @override
  String get breaksSet => 'Ayarla';

  @override
  String breaksDialog(String name) {
    return '$name: mola';
  }

  @override
  String get breaksEyes => 'Göz dinlendirme hatırlatması';

  @override
  String get breaksEyesHint =>
      '20 dakikada bir, 20 saniye uzağa bakmayı hatırlatır';

  @override
  String get breaksEvery => 'Kaç dakikada bir mola?';

  @override
  String get breaksNone => 'Mola yok';

  @override
  String breaksMinutes(int count) {
    return '$count dk';
  }

  @override
  String get breaksLength => 'Mola ne kadar sürsün?';

  @override
  String get breaksForce => 'Zorunlu mola';

  @override
  String get breaksForceHint =>
      'Mola boyunca ekran kararır; bir dakika önce haber verilir. Ebeveyn şifresi molayı bitirir. Kapalıysa yalnız hatırlatılır';

  @override
  String breaksForced(int every, int length) {
    return '$every dakikada bir $length dk zorunlu mola';
  }

  @override
  String breaksReminder(int every, int length) {
    return '$every dakikada bir $length dk mola hatırlatması';
  }

  @override
  String get breaksEyesOn => 'göz dinlendirme';

  @override
  String get balanceNowRest => 'Mola sürüyor';

  @override
  String get auditBalanceBreaks => 'Mola ayarı değiştirildi';

  @override
  String get taskTitle => 'Görevler';

  @override
  String get taskHint =>
      'Görev bitince kazanılan süre. Çocuk bilgisayarda “Bitirdim” der; süre siz onaylayınca o günün sınırına eklenir.';

  @override
  String taskCount(int count) {
    return '$count görev';
  }

  @override
  String get taskDaily => 'Her gün';

  @override
  String get taskDailyHint => 'Kapalıysa görev onaylanınca silinir';

  @override
  String taskBonus(int count) {
    return '$count dk kazandırır';
  }

  @override
  String taskBonusFor(String app, int count) {
    return '$app için $count dk kazandırır';
  }

  @override
  String get taskWaiting => 'Onay bekliyor';

  @override
  String get taskDone => 'Bugün onaylandı';

  @override
  String get taskDenied => 'Onaylanmadı';

  @override
  String get taskAdd => 'Görev ekle';

  @override
  String get taskAddShort => 'Ekle';

  @override
  String get taskEdit => 'Görevi değiştir';

  @override
  String get taskName => 'Görev';

  @override
  String get taskMinutes => 'Ne kadar süre kazandırsın?';

  @override
  String get taskWhere => 'Süre nereye eklensin?';

  @override
  String get taskNoLimit =>
      'Önce günlük süre koyun; kazanılan süre ona eklenir';

  @override
  String get taskApproveTitle => 'Yapıldı';

  @override
  String get taskApprove => 'Onayla';

  @override
  String get taskNotYet => 'Henüz yapılmadı';

  @override
  String get taskRemove => 'Görevi sil';

  @override
  String taskRemoveConfirm(String name) {
    return '$name silinsin mi?';
  }

  @override
  String taskAsking(String account, String name) {
    return '$account görevini bitirdi: $name';
  }

  @override
  String taskApproveGive(int count) {
    return 'Onayla, $count dk ver';
  }

  @override
  String get taskFinished => 'Bitirdim';

  @override
  String get auditBalanceTaskSave => 'Görev kaydedildi';

  @override
  String get auditBalanceTaskRemove => 'Görev silindi';

  @override
  String get auditBalanceTaskAnswer => 'Görev yanıtlandı';

  @override
  String get allBalanceTitle => 'Bütün bilgisayarlarda bugün';

  @override
  String get allBalanceHint => 'Çocukların süresi tek yerde';

  @override
  String get allBalanceTotal => 'Bugün toplam';

  @override
  String allBalanceOn(int count) {
    return '$count bilgisayarda';
  }

  @override
  String get allBalanceMissing =>
      'Bilgisayarların bazılarından bilgi alınamadı; toplam eksik olabilir.';

  @override
  String get allBalanceSeparate =>
      'Aynı adlı hesaplar toplanır. Her bilgisayarın sınırı ayrıdır: birinde süre dolunca ötekinde işlemeye devam eder. Toplamı sınırlamak için süreyi bilgisayarlar arasında bölün.';

  @override
  String get allBalanceNoReach => 'Ulaşılamadı';

  @override
  String get allBalanceLoading => 'Bağlanılıyor…';

  @override
  String get allBalanceNone => 'Sınırı olan hesap yok';

  @override
  String get allBalanceNoneHint => 'Süre koymak için dokunun';

  @override
  String get sectionNetworkGuard => 'Güvenlik ağı';

  @override
  String get overviewNetworkGuard => 'Bu cihazda kapalı siteler';

  @override
  String get networkGuardLocal => 'Kuralları hangi cihazın göndereceğini seçin';

  @override
  String get networkGuardInstall =>
      'Kurulu değil; seçilen siteleri bu cihazda kapatır';

  @override
  String get networkGuardUpdate => 'Yeni sürüm var';

  @override
  String get networkGuardAlertOffer =>
      'Güvenlik ağı durursa bildirim gelsin mi?';

  @override
  String get pcAlertGuard => 'Güvenlik ağı durunca';

  @override
  String get pcAlertGuardSubtitle =>
      'Yalnız bu telefon yöneticiyse; kaldırılırsa da haber verilir';

  @override
  String get guardHubHint => 'Cihazlarda seçilen siteleri kapatın';

  @override
  String get guardHubIntro =>
      'Seçtiğiniz siteleri bu cihazda ya da eşli cihazlarda kapatır. Eklenti yalnız denetlenecek cihaza kurulur; her cihaz kendi internetini denetler.';

  @override
  String get guardHubDevices => 'Denetlenebilecek cihazlar';

  @override
  String get guardHubNoReach => 'Ulaşılamadı; yeniden denemek için dokunun';

  @override
  String get guardHubAbsent => 'Kurulu değil';

  @override
  String get guardHubNoManager => 'Kurulu; yönetici seçilmemiş';

  @override
  String get guardHubOther => 'Kuralları başka bir cihaz yönetiyor';

  @override
  String get guardHubManaged => 'Kuralları bu cihaz yönetiyor';

  @override
  String get guardHubProblem => 'Kurallar uygulanamıyor';

  @override
  String get guardHubStopped => 'Çalışmıyor; internet açık';

  @override
  String guardHubHow(String device) {
    return '$device cihazında Uzaktan Kontrol\'ü açın, Güvenlik ağı sayfasından kurun. Uzaktan kurulamaz.';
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
      'Bu cihazdaki kurallar ve yönetici silinir, bütün siteler açılır. Yönetici telefonuna haber gider.';

  @override
  String get guardRemoveYes => 'Kaldır';

  @override
  String get guardRemoveFailed => 'Güvenlik ağı kaldırılamadı';

  @override
  String get phoneChildTitle => 'Çocuk modu';

  @override
  String get phoneChildHint =>
      'Telefonu çocuğa verirken yalnız seçtiğiniz uygulamalar açılır';

  @override
  String get phoneChildIntro =>
      'Açınca yalnız seçtiğiniz uygulamalar ve telefon (aramalar, acil arama) kullanılabilir. Çıkmak için parola gerekir.';

  @override
  String get phoneChildNeedAccess => 'Erişilebilirlik izni gerekiyor';

  @override
  String get phoneChildAccessWhy =>
      'Öndeki uygulamanın adını görüp izinli olmayanı kapatmak için';

  @override
  String get phoneChildNeedPassword => 'Önce çocuk modu parolası belirleyin';

  @override
  String get phoneChildNeedApps => 'En az bir uygulama seçin';

  @override
  String get phoneChildApps => 'İzinli uygulamalar';

  @override
  String phoneChildAppsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uygulama',
      zero: 'Seçilmedi',
    );
    return '$_temp0';
  }

  @override
  String get phoneChildTime => 'Süre';

  @override
  String get phoneChildTimeHint =>
      'Yalnız ekran açıkken işler; bitince uygulamalar kapanır';

  @override
  String get phoneChildNoLimit => 'Sınırsız';

  @override
  String get phoneChildPassword => 'Çocuk modu parolası';

  @override
  String get phoneChildPasswordSet => 'Belirlendi; değiştirmek için dokunun';

  @override
  String get phoneChildPasswordNone => 'Belirlenmedi';

  @override
  String get phoneChildPasswordRule =>
      '4–12 rakam. Telefonun ekran kilidinden farklı seçin.';

  @override
  String get phoneChildPasswordAgain => 'Parola yeniden';

  @override
  String get phoneChildPasswordMismatch => 'Parolalar aynı değil';

  @override
  String get phoneChildFinger => 'Parmak iziyle de çıkılsın';

  @override
  String get phoneChildFingerHint =>
      'Telefonda çocuğun parmak izi kayıtlıysa açmayın';

  @override
  String get phoneChildStart => 'Çocuk modunu başlat';

  @override
  String get phoneChildLimits =>
      'Parolayı unutursanız telefonu güvenli modda açıp Uzaktan Kontrol\'ün erişilebilirlik iznini kapatın. Bu yolu bilen bir çocuk da kullanabilir; mod kesin bir kilit değildir.';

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
      'Eşleşmiş bilgisayarlar gelen aramayı yanıtlayabilir ya da reddedebilir. Konuşma telefonda sürer';

  @override
  String get btBackground => 'Arka planda bağlı kal';

  @override
  String get btBackgroundHint =>
      'Bağlıyken başka uygulamaya geçince ya da ekran kapanınca bağlantı sürer. Bildirimden sayfa değiştirebilir, bağlantıyı kesebilirsiniz';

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
      'Uygulama açıkken günde bir kez GitHub\'daki sürüm sayfasına bakar. Hiçbir bilgin gönderilmez.';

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
      'İndirilir, denetlenir ve kurulur. Windows yönetici onayı sorar; uygulama kapanır ve bitince yeniden açılır.';

  @override
  String get updateHintPhone =>
      'İndirilir ve denetlenir; sonra Android kurma onayını sorar.';

  @override
  String updateDownloading(int percent) {
    return 'İndiriliyor: %$percent';
  }

  @override
  String get updatePreparing => 'Hazırlanıyor…';

  @override
  String get updateStarted =>
      'Kurulum başladı. Uygulama birazdan kapanıp yeniden açılacak.';

  @override
  String get updateWaiting => 'Android\'in kurma onayı bekleniyor.';

  @override
  String get updatePermission =>
      'Açılan ayarda bu uygulamaya yükleme izni ver, sonra yeniden dene.';

  @override
  String get updateCancelled => 'Onay verilmedi; güncelleme kurulmadı.';

  @override
  String get updateOffline =>
      'Sürüm sayfasına ulaşılamadı. İnternet bağlantını denetle.';

  @override
  String get updateUntrusted =>
      'İndirilen dosya güvenlik denetiminden geçmedi; kurulmadı.';

  @override
  String get updateBusy => 'Başka bir güncelleme sürüyor.';

  @override
  String get updateFailed => 'Güncelleme tamamlanamadı.';

  @override
  String updateLastFailed(String version) {
    return '$version sürümüne geçiş tamamlanamadı; önceki sürüm çalışıyor.';
  }

  @override
  String get updateUnsupported =>
      'Bu kopya sürüm anahtarıyla derlenmediği için kendini güncelleyemez. Yeni sürümü elle kur.';

  @override
  String get sectionFolderSync => 'Klasör eşitleme';

  @override
  String get overviewFolderSync => 'Bir klasör iki cihazda hep aynı kalsın';

  @override
  String get syncIntro =>
      'Telefondaki ve bilgisayardaki iki klasör aynı tutulur: birinde eklenen, değişen ya da silinen dosya ötekine de geçer. Silinen ve değişen dosyaların eski hâli, klasörün içindeki “Silinenler (Remote Control)” klasöründe 30 gün durur.';

  @override
  String get syncAdd => 'Klasör ekle';

  @override
  String get syncPickPhone => 'Önce telefondaki klasörü seçin';

  @override
  String get syncAccess =>
      'Klasörleri okuyup yazmak için “Tüm dosyalara erişim” izni gerekir';

  @override
  String get syncUnsupported =>
      'Bu klasör eşitlenemez; telefonun deposundan bir klasör seçin';

  @override
  String get syncWhole =>
      'Bütün depolama eşitlenemez; içinden bir klasör seçin';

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
      'Telefonda bir şey değişince birkaç dakika içinde; bilgisayardaki değişiklikler uygulama açıkken dakikada bir, kapalıyken yaklaşık 15 dakikada bir alınır';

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
    return '$n dosya iki yanda da değişmişti; iki sürüm de duruyor, telefondakinin adında “telefondaki” yazar';
  }

  @override
  String syncFailed(int n) {
    return '$n dosya yapılamadı ya da o sırada kullanılıyordu; sonraki eşitlemede yeniden denenir';
  }

  @override
  String syncSkipped(int n) {
    return '$n dosyanın adı Windows’ta kullanılamıyor (ör. : ya da ?); telefonda yeniden adlandırın';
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
      'Bilgisayardaki klasör bulunamadı; hiçbir şey değişmedi';

  @override
  String get syncErrorLocal =>
      'Telefondaki klasör bulunamadı ya da okunamadı; hiçbir şey değişmedi';

  @override
  String get syncErrorPhoneSpace => 'Telefonda yer kalmadı';

  @override
  String get syncErrorTooMany => 'Klasörde çok fazla dosya var (en çok 50.000)';

  @override
  String get syncErrorConnection =>
      'Bilgisayara ulaşılamadı; kalanı sonra eşitlenir';

  @override
  String get syncErrorOther => 'Eşitleme tamamlanamadı';

  @override
  String get syncCancelled => 'Durduruldu; kalanı sonra eşitlenir';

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
      'Kayıt başladı. Karşı cihazda kaydedildiği yazar. Kayıtta ses yoktur.';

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
      'Karşı cihaz \"kaydediliyor\" yazısını gösteremediği için kayıt başlamadı. Telefonda Remote Control bildirimleri açık olmalı; bilgisayarda oturum açık olmalı.';

  @override
  String get screenRecordUnsupported => 'Bu cihazın ekranı kaydedilemiyor';

  @override
  String get auditScreenRecord => 'Ekran kaydı';

  @override
  String get guestAccess => 'Misafir erişimi';

  @override
  String get guestAccessHint =>
      'Birine süreli olarak yalnız ekranı izleme izni verin';

  @override
  String get guestCreate => 'Misafir kodu';

  @override
  String get guestPickTitle => 'Misafir ne kadar izlesin?';

  @override
  String get guestPickBody =>
      'Süre misafir bağlanınca başlar. Misafir yalnız ekranı izler; dokunamaz, dosyaları ve bildirimleri göremez, kaydedemez.';

  @override
  String guestOffer(String time) {
    return 'Bu kod misafir içindir: $time boyunca yalnız ekranı izler.';
  }

  @override
  String guestLeft(String time) {
    return 'Misafir · $time kaldı';
  }

  @override
  String get guestMark => 'Misafir';

  @override
  String get guestHere =>
      'Bu cihazda misafirsiniz: yalnız ekranını izleyebilirsiniz. Süre dolunca bağlantı kapanır.';

  @override
  String get guestEnded =>
      'Misafir erişiminiz bitti. Yeniden izlemek için cihazın sahibinden yeni bir kod isteyin.';

  @override
  String guestSasBody(String clientName) {
    return '$clientName misafir olarak yalnız ekranı izlemek istiyor. Onun ekranındaki kod bununla aynıysa onaylayın; farklıysa reddedin.';
  }

  @override
  String get errGuestStrict =>
      'Sıkı mod açıkken misafir alınamaz. Önce sıkı modu kapatın.';

  @override
  String get errGuestOnly => 'Misafir yalnız ekranı izleyebilir.';

  @override
  String get errAlreadyPaired =>
      'Bu cihaz zaten eşleşmiş; misafir koduna gerek yok.';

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
    return '$action — $device. Kaydedilmemiş işler kaybolabilir.';
  }

  @override
  String get voiceExamples =>
      'Örnek: \"Bilgisayarı kilitle\", \"Sesi yüzde 30 yap\", \"Sonraki şarkı\", \"Spotify\'ı aç\", \"Telefonumu bul\", \"Ekranı göster\"';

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
      'Sesli komut için mikrofon izni gerekir. İzni telefonun ayarlarından verebilirsiniz.';

  @override
  String get voiceUnavailable =>
      'Bu telefonda konuşma tanıma hizmeti yok ya da kapalı.';

  @override
  String get voiceNoLanguage =>
      'Telefonun konuşma tanıması bu dili bilmiyor. Dil paketini telefonun ayarlarından indirin.';

  @override
  String get voiceNoMatch => 'Bir şey duyamadım.';

  @override
  String get voiceNetwork => 'Konuşma tanıma internete ulaşamadı.';

  @override
  String get voiceBusy => 'Mikrofon şu anda başka bir işte.';

  @override
  String get voiceFailed => 'Konuşma tanınamadı. Yeniden deneyin.';
}
