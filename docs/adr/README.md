# Mimari Karar Kayıtları (ADR)

Yeni karar için [şablonu](template.md) kopyala, sıradaki numarayı ver. Süreç: [ADR-0001](0001-record-architecture-decisions.md).

| # | Karar | Durum | Veren |
|---|---|---|---|
| [0001](0001-record-architecture-decisions.md) | Mimari kararları ADR olarak kaydetmek | Kabul | Kullanıcı |
| [0002](0002-monorepo-with-separate-projects.md) | Ayrı projeler, tek depo | Kabul | Kullanıcı / Öneri |
| [0003](0003-native-flutter-controllers.md) | Kumanda arayüzü Flutter native uygulama | Kabul | Kullanıcı |
| [0004](0004-lan-and-vpn-only-networking.md) | Yalnızca LAN + VPN; aracı sunucu yok | Kabul | Kullanıcı |
| [0005](0005-windows-agent-service-and-session-helper.md) | Windows ajanı = servis + oturum yardımcısı | Kabul | Kullanıcı / Öneri |
| [0006](0006-go-for-windows-agent.md) | Windows ajanı Go ile | Kabul | Öneri → Kullanıcı onayı |
| [0007](0007-kotlin-android-agent-in-single-apk.md) | Android ajanı Kotlin, tek APK | Kabul | Öneri |
| [0008](0008-shared-dart-packages.md) | Ortak Dart paketleri | Kabul | Öneri |
| [0009](0009-tls-websocket-json-control-protocol.md) | TLS WebSocket + JSON kontrol kanalı | Kabul | Öneri |
| [0010](0010-webrtc-for-screen-and-input.md) | Ekran WebRTC, giriş DataChannel | Kabul | Öneri |
| [0011](0011-mdns-discovery-with-manual-fallback.md) | mDNS keşif + elle ekleme | Kabul | Öneri |
| [0012](0012-pairing-and-certificate-pinning.md) | Eşleştirme + sertifika sabitleme | Kabul | Öneri |
| [0013](0013-android-screen-sharing-consent-mode.md) | "Ekran paylaşımını açık tut" ayarı | Kabul | Kullanıcı |
| [0014](0014-android-idle-reachability.md) | Android uykudayken erişilebilir | Kabul | Öneri |
| [0015](0015-no-paid-code-signing.md) | Ücretli kod imzalama yok | Kabul | Öneri |
| [0016](0016-documentation-structure.md) | Dokümantasyon yapısı, İngilizce adlar | Kabul | Kullanıcı |
| [0017](0017-sas-pairing-for-manual-code-entry.md) | Elle kod girişinde SAS ile eşleştirme | Kabul | Kullanıcı |
| [0018](0018-riverpod-state-management.md) | Flutter durum yönetimi Riverpod | Kabul | Öneri |
| [0019](0019-local-admin-channel.md) | Masaüstü ↔ yerel servis yönetim kanalı | Kabul | Öneri |
| [0020](0020-service-session-helper-ipc.md) | Servis ↔ `rc-session` IPC ve yaşam döngüsü | Kabul | Öneri |
| [0021](0021-pc-control-actions.md) | PC kontrol eylemleri (güç, işlemler, yetenekler) | Kabul | Kullanıcı |
| [0022](0022-file-transfer-protocol.md) | Dosya işlemleri ve devam ettirilebilir aktarım | Kabul | Öneri |
| [0023](0023-file-system-access-scope.md) | PC dosya sistemine erişim kapsamı ve yetkisi | Kabul | Kullanıcı |
| [0024](0024-android-agent-structure.md) | Android ajanının yapısı, sunucu yığını ve yaşam döngüsü | Kabul | Kullanıcı |
| [0025](0025-android-control-actions.md) | Android kontrol eylemleri ve protokol eklemeleri | Kabul | Kullanıcı |
| [0026](0026-android-file-access-scope.md) | Android dosya sistemine erişim kapsamı | Kabul | Kullanıcı |
| [0027](0027-pc-screen-capture-and-encoding.md) | PC ekran yakalama, kodlama ve WebRTC'nin yeri | Kabul | Kullanıcı |
| [0028](0028-secure-desktop-and-uipi.md) | Güvenli masaüstü (UAC, kilit ekranı) ve yükseltilmiş pencerelere giriş | Kabul | Kullanıcı |
| [0029](0029-hidden-indicator-for-admin-sessions.md) | Yönetici bağlantısında "ekran izleniyor" göstergesini gizleme | Kabul | Kullanıcı |
| [0030](0030-android-screen-streaming-and-control.md) | Android ekran yayını, uzaktan kontrol ve kilitli telefona erişim | Kabul | Kullanıcı |
| [0031](0031-android-auto-consent.md) | Android ekran kaydı onayının otomatik verilmesi | Kabul | Kullanıcı |
| [0032](0032-windows-installer-inno-setup.md) | Windows kurulum paketi Inno Setup 6 ile | Kabul | Kullanıcı |
| [0033](0033-apk-release-signing-key.md) | APK sürüm imzası: kendi anahtar, repo dışında | Kabul | Kullanıcı |
| [0034](0034-automatic-reconnect.md) | Bağlantı kopunca otomatik yeniden bağlanma | Kabul | Kullanıcı |
| [0035](0035-pc-to-pc-keyboard-capture-and-pointer.md) | PC'den PC'ye kontrol: klavye yakalama, imleç ve tam ekran | Kabul | Kullanıcı |
| [0036](0036-ui-navigation-and-theming.md) | Arayüz gezinmesi, temalar ve kumanda tercihleri | Kabul | Kullanıcı |
| [0037](0037-apps-menu.md) | Uygulamalar menüsü: açma, pencereler arası geçiş, kapatma | Kabul | Kullanıcı |
| [0038](0038-clipboard-sharing.md) | Pano paylaşımı: elle, yalnız metin, iki yön | Kabul | Kullanıcı |
| [0039](0039-notification-mirroring.md) | Bildirim yansıtma: telefon bildirimleri PC'de | Kabul | Kullanıcı |
| [0040](0040-gamepad.md) | Telefonu PC'de oyun kolu olarak kullanma | Kabul | Kullanıcı |
| [0041](0041-bluetooth-input-device.md) | Telefonu Bluetooth klavye, fare ve oyun kolu olarak kullanma | Kabul edildi | Kullanıcı |
| [0042](0042-bluetooth-transport.md) | Ağ yokken bağlantının Bluetooth'tan yürümesi | Kabul | Kullanıcı; ayrıntılar öneri |
| [0043](0043-automatic-clipboard-sync.md) | Panonun kendiliğinden eşitlenmesi (ADR-0038'in bir bölümünün yerine) | Kabul | Kullanıcı; ayrıntılar öneri |
| [0044](0044-gamepad-driver-setup.md) | Oyun kolu sürücüsünü uygulamadan kurma (ADR-0040 §7 yerine) | Kabul | Kullanıcı; ayrıntılar öneri |
| [0045](0045-open-remote-files.md) | Uzak dosyayı dokunarak açma | Kabul | Kullanıcı; ayrıntılar öneri |
| [0046](0046-shortcut-panel.md) | Kısayol paneli | Kabul | Kullanıcı; ayrıntılar öneri |
| [0047](0047-pc-audio-streaming.md) | Bilgisayarın sesini telefonda dinleme | Kabul | Kullanıcı; ayrıntılar öneri |
| [0048](0048-presentation-remote.md) | Sunum kumandası | Kabul | Kullanıcı; ayrıntılar öneri |
| [0049](0049-photo-backup.md) | Fotoğraf yedekleme | Kabul | Kullanıcı; ayrıntılar öneri |
| [0050](0050-pc-alerts.md) | Bilgisayar uyarıları | Kabul | Kullanıcı; ayrıntılar öneri |
| [0051](0051-notification-reply.md) | Bildirime bilgisayardan yanıt | Kabul | Kullanıcı; ayrıntılar öneri |
| [0052](0052-share-files-to-pc.md) | Paylaş menüsünden bilgisayara dosya | Kabul | Kullanıcı; ayrıntılar öneri |
| [0053](0053-clipboard-images.md) | Panoda görsel | Kabul | Kullanıcı; ayrıntılar öneri |
| [0054](0054-find-my-phone.md) | Telefonumu bul | Kabul | Kullanıcı; ayrıntılar öneri |
| [0055](0055-automations.md) | Otomasyonlar | Kabul | Kullanıcı; ayrıntılar öneri |
| [0056](0056-remote-mouse-and-keyboard.md) | Ekran yayını olmadan fare ve klavye | Kabul | Kullanıcı; ayrıntılar öneri |
| [0057](0057-file-search-and-folder-download.md) | Dosya arama ve klasör indirme | Kabul | Kullanıcı; ayrıntılar öneri |
| [0058](0058-home-screen-shortcuts.md) | Ana ekran kısayolları | Kabul | Kullanıcı; ayrıntılar öneri |
| [0059](0059-now-playing-card.md) | Çalan medya kartı | Kabul | Kullanıcı; ayrıntılar öneri |
| [0060](0060-incoming-calls.md) | Gelen arama | Kabul | Kullanıcı; ayrıntılar öneri |
| [0061](0061-phone-as-webcam.md) | Telefonu kamera yapma | Kabul | Kullanıcı; ayrıntılar öneri |
| [0062](0062-kept-device-addresses.md) | Elle eklenen adresler sınırsız ve korunur | Kabul | Kullanıcı; ayrıntılar öneri |
| [0063](0063-admin-elevation-and-audit.md) | Yönetici Modu ve denetim günlüğü | Kabul | Kullanıcı; ayrıntılar öneri |
| [0064](0064-sqlite-database.md) | Bilgisayarda SQLite veritabanı | Kabul | Kullanıcı; ayrıntılar öneri |
| [0065](0065-remote-settings-and-strict-mode.md) | Uzaktan cihaz ayarları ve sıkı mod | Kabul | Kullanıcı; ayrıntılar öneri |
| [0066](0066-messaging.md) | Mesajlaşma | Kabul | Kullanıcı; ayrıntılar öneri |
| [0067](0067-transparent-calls.md) | Şeffaf sesli ve görüntülü görüşme | Kabul | Kullanıcı; ayrıntılar öneri |
| [0068](0068-digital-balance.md) | Dijital denge: kullanım sayacı ve süre sınırı | Kabul | Kullanıcı; ayrıntılar öneri |
| [0069](0069-dim-and-sleep-actions.md) | Süre dolunca karartma ve uyku | Kabul | Kullanıcı; ayrıntılar öneri |
| [0070](0070-shared-account-and-parent-password.md) | Ortak hesap ve ebeveyn parolası | Kabul | Kullanıcı; ayrıntılar öneri |
| [0071](0071-child-in-use-mode.md) | "Şimdi çocuk kullanıyor" | Kabul | Kullanıcı; ayrıntılar öneri |
| [0072](0072-per-day-limits-and-holidays.md) | Güne göre süre ve tatiller | Kabul | Kullanıcı; ayrıntılar öneri |
| [0073](0073-child-profiles.md) | Çocuk profilleri ve önerilen ayarlar | Kabul | Öneri (plan onaylı) |
| [0074](0074-child-screen-and-transparency.md) | Çocuk ekranı ve "Ne görülüyor?" | Kabul | Öneri (plan onaylı) |
| [0075](0075-protection-guide.md) | Koruma rehberi, kapalı kalma ve açık kapılar | Kabul | Öneri (plan onaylı) |
| [0076](0076-parent-quick-actions.md) | Telefondan hızlı işlemler ve işlem başına onay | Kabul | Öneri (plan onaylı) |
| [0077](0077-app-allow-list.md) | İzinli ve engelli uygulamalar | Kabul | Öneri (plan onaylı) |
| [0078](0078-new-app-approval.md) | Yeni uygulama onayı | Kabul | Öneri (plan onaylı) |
| [0079](0079-app-categories.md) | Uygulama kategorileri | Kabul | Öneri (plan onaylı) |
| [0080](0080-homework-mode.md) | Ödev saati | Kabul | Öneri (plan onaylı) |
| [0081](0081-weekly-summary.md) | Haftalık özet | Kabul | Öneri (plan onaylı) |
| [0082](0082-breaks.md) | Mola ve göz dinlendirme | Kabul | Öneri (plan onaylı) |
| [0083](0083-earned-time.md) | Görevle kazanılan süre | Kabul | Öneri (plan onaylı) |
| [0084](0084-multiple-computers.md) | Birden çok bilgisayar ve ortak süre | Kabul | Öneri (plan onaylı) |
| [0085](0085-network-guard-bridge.md) | Güvenlik ağı köprüsü | Kabul | Kullanıcı |
| [0086](0086-network-guard-screens.md) | Güvenlik ağı ekranları sabit sürümle alınır | Kabul | Kullanıcı |
| [0087](0087-android-network-guard-bridge.md) | Android'de Güvenlik ağı köprüsü | Kabul | Kullanıcı |
| [0088](0088-network-guard-install.md) | Güvenlik ağı motorunu uygulama kurar | Kabul | Kullanıcı |
| [0089](0089-network-guard-hub.md) | Güvenlik ağı uygulamanın parçası gibi kullanılır | Kabul | Kullanıcı |
| [0090](0090-phone-child-mode.md) | Telefonda çocuk modu | Kabul | Kullanıcı |
| [0091](0091-answer-calls-from-pc.md) | Aramayı bilgisayardan yanıtlama ve reddetme | Kabul | Kullanıcı |
| [0092](0092-background-bluetooth-input.md) | Bluetooth klavye arka planda bağlı kalabilir | Kabul | Kullanıcı |
| [0093](0093-english-interface.md) | İngilizce arayüz | Kabul | Kullanıcı |
| [0094](0094-in-app-update.md) | Uygulama içinden güncelleme | Kabul | Kullanıcı |
| [0095](0095-folder-sync.md) | Klasör eşitleme | Kabul | Kullanıcı |
| [0096](0096-screen-recording.md) | Ekran kaydı | Kabul | Kullanıcı |
| [0097](0097-guest-access.md) | Misafir erişimi | Kabul | Kullanıcı |
| [0098](0098-voice-commands.md) | Sesli komut | Kabul | Kullanıcı |
| [0099](0099-digital-balance-plugin.md) | Dijital denge ayrı kurulan eklentidir | Kabul | Kullanıcı |
| [0100](0100-plugins-in-setup.md) | Eklentiler kurulum ekranından da kurulur | Kabul | Kullanıcı |
| [0101](0101-supervised-people.md) | Denetlediklerim: kişiler, yaşa göre süre, bağlı hesap | Kabul | Kullanıcı |
| [0102](0102-give-to-person.md) | Bilgisayarı kişi seçerek verme | Kabul | Kullanıcı |
| [0103](0103-play-while-downloading.md) | Video inerken oynar | Kabul | Kullanıcı |
| [0104](0104-photo-preview.md) | Fotoğrafın önce küçük hali | Kabul | Kullanıcı |
| [0105](0105-settings-lock.md) | Ayar kilidi | Kabul | Kullanıcı (kilit, tek onay, ebeveyn parolası); yöntem öneri |
| [0106](0106-lock-while-handed-over.md) | Kendi hesabını verirken kilit | Kabul | Kullanıcı (verince kilitlenme, yönetici uyarısı); yöntem öneri |
| [0107](0107-lock-permission-and-recovery.md) | Kilitte izin ve kurtarma | Kabul | Kullanıcı (10 dakika izin, kurtarma kodu, yedek yönetici); yöntem öneri |
| [0108](0108-android-settings-lock.md) | Telefonda ayar kilidi | Kabul | Kullanıcı (telefonda da kilit, sınırlar açık yazılsın); yöntem öneri |
| [0109](0109-lock-functions.md) | Seçili işlevleri kilitleme | Kabul | Kullanıcı (işlevler tek tek kilitlensin); yöntem öneri |
| [0110](0110-lock-app.md) | Uygulamanın tamamını kilitleme | Kabul | Kullanıcı (yalnız kilit ekranı kalsın, yönetim sürsün); yöntem öneri |
| [0111](0111-phone-daily-limit.md) | Telefonda günlük süre | Kabul | Kullanıcı (süre ve kural uzaktan konsun); yöntem öneri |
| [0112](0112-shared-time.md) | İki bilgisayarda ortak süre | Kabul | Kullanıcı (süre tek olsun); yöntem öneri |
| [0113](0113-browser-sites.md) | Dijital denge siteleri de görür | Kabul | Kullanıcı (siteler de görülsün); yöntem öneri |
| [0114](0114-fingerprint-approval.md) | Parola yerine telefonun parmak izi | Kabul | Kullanıcı (parola yerine parmak izi); yöntem öneri |
| [0115](0115-cursor-position.md) | Uzak ekranda imlecin yerini gönderme | Kabul | Kullanıcı |
| [0116](0116-call-without-prompt.md) | Yönetici Modu açıkken sormadan görüşme | Kabul | Kullanıcı |
| [0117](0117-password-for-shutdown.md) | Karartılmış ekranda kapatmak şifre isteyebilir | Kabul | Kullanıcı (kapatma şifre istesin); yöntem öneri |
| [0118](0118-drawn-help-pictures.md) | Rehber ve Yardım resimleri uygulamada çizilir | Kabul | Kullanıcı (plan), yöntem öneri |

"Öneri" = tasarımı yazanın kararı; kullanıcı itiraz etmediği için geçerli, yeni bir ADR ile değiştirilebilir.
