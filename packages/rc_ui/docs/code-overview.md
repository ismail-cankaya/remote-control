# rc_ui — Kod Açıklaması

## Özet

- **Ne yapar:** İki kumanda uygulamasının (`desktop-app`, `mobile-app`) paylaştığı arayüz katmanı: ekranlar, tema, Türkçe metinler. İleride platform çiftine göre giriş eşlemeleri de burada olacak ([ADR-0008](../../../docs/adr/0008-shared-dart-packages.md)).
- **Şu anki kapsam (Faz 2):** Material 3 tema, Türkçe metinler, Riverpod durumu (eşleşmiş cihazlar güvenli depoda, mDNS keşfi, ajan kapısı, panel oturumu), cihaz listesi, cihaz ekleme (QR + elle kod/SAS), SAS penceresi, cihaz paneli (Genel: güç, sistem bilgisi, ses; İşlemler), kumanda adı ayarı ([ADR-0018](../../../docs/adr/0018-riverpod-state-management.md)).
- **Çalıştırma:**
  ```powershell
  cd packages/rc_ui
  flutter pub get
  flutter gen-l10n   # ARB değişince — üretilen dosyalar commit edilir
  flutter test
  flutter analyze
  ```
- **Klasör yapısı:**
  ```
  lib/rc_ui.dart                    # dışa açık API
  lib/l10n/rc_tr.arb                # Türkçe metinler (şablon); rc_en.arb: İngilizcesi
  lib/src/l10n/                     # flutter gen-l10n çıktısı (elle düzenlenmez, commit edilir)
  lib/src/theme.dart                # buildRcTheme(mod, tema), ölçüler, yazı tipi lisansı
  lib/src/theme/                    # RcColors (ThemeExtension), rcPalette (beş tema × iki mod)
  fonts/                            # gömülü Manrope (400–800) ve OFL lisansı
  lib/src/state/providers.dart      # Riverpod sağlayıcıları
  lib/src/state/paired_agent_store.dart  # PairedAgentStore / SecurePairedAgentStore
  lib/src/state/agent_discovery.dart     # DiscoveredAgent / BonsoirAgentDiscovery
  lib/src/state/agent_gateway.dart       # AgentGateway / SasSession / RcAgentGateway
  lib/src/state/elevation.dart           # elevationProvider(deviceId; null: bu PC): durum ve kalan süre
  lib/src/widgets/admin_mode.dart        # AdminModeRow, withElevation (admin_required → parola → yeniden dene)
  lib/src/state/agent_session.dart       # AgentSession / RcAgentSession (panel bağlantısı; PcControl + FsClient)
  lib/src/state/files_providers.dart     # FilePrefsStore, showHidden, fsRoots/fsListing sağlayıcıları
  lib/src/state/transfers.dart           # aktarım kuyruğu: TransferGateway, DownloadSink, UploadSource, transfersProvider
  lib/src/state/panel_providers.dart     # oturum, yetenek, sistem bilgisi, güç, ses sağlayıcıları
  lib/src/screens/                  # devices, add_device, sas_dialog, client_name_dialog, error_text
  lib/src/screens/this_device/      # "Bu cihaz": admin_gateway (arayüz + sağlayıcılar), this_device_screen, pairing_offer_card, paired_clients_list
  lib/src/screen/                   # Faz 5 ekran yayını: screen_peer, webrtc_screen_peer, screen_session, screen_tab, screen_view_screen, special_keys_bar, elevation_dialog, stats_overlay; input/ (giriş eşleme)
  lib/src/screens/panel/            # cihaz paneli: device_panel_screen, general_tab, screen_tab (Ekran), processes_tab, files_tab + file_actions + transfers_sheet, power/audio/system bölümleri, android_controls_section
  l10n.yaml                         # gen-l10n ayarları
  test/fakes.dart                   # sahte depo/keşif/kapı + test uygulaması
  test/fake_admin.dart              # AdminGateway sahtesi: çağrıları kaydeder, olay yayınlar
  test/*_test.dart                  # widget ve durum testleri
  ```

## Detaylı

### Tema: `theme.dart`, `theme/` (ADR-0036 §5)

- `RcThemeId` × `Brightness` → `rcPalette` → `RcColors` (18 anlamlı renk). Kaynak `docs/design/ui-redesign/palettes.json`; test birebir eşitliği ve metin karşıtlığını (≥ 4,5:1) denetler.
- Ekranlar `RcColors.of(context)` ya da ondan türeyen `ColorScheme`'i kullanır; sabit renk yazılmaz.
- Manrope pakete gömülüdür (Google Fonts dağıtımı, OFL). `registerRcLicenses()` uygulamaların `main`'inde çağrılır.

### Material bileşenleri: `package:material_ui`

- Flutter 3.47'den itibaren `package:flutter/material.dart` kullanımdan kalktı; Material bileşenleri ayrı `material_ui` paketine taşındı. Bu projede tüm Material importları `package:material_ui/material_ui.dart` üzerinden yapılır.

### Yerelleştirme (`RcLocalizations`)

- `l10n.yaml`: şablon `lib/l10n/rc_tr.arb`, çıktı `lib/src/l10n/rc_localizations.dart`, sınıf `RcLocalizations`, `nullable-getter: false` (`RcLocalizations.of(context)` null dönmez).
- **Neden üretilen dosyalar commit ediliyor:** `flutter: generate: true` yalnızca *uygulamanın kendi* `pub get`'inde çalışır; uygulamalar bu paketi `path:` bağımlılığı olarak kullandığında paketin l10n'u üretilmez. Bu yüzden ARB değiştiğinde `flutter gen-l10n` çalıştırılır ve `lib/src/l10n/` commit edilir.
- Üretilen kod kullanımdan kalkmış `GlobalMaterialLocalizations`'ı kullandığı için analiz dışında tutulur (`analysis_options.yaml`).
- **Yeni metin eklemek:** `rc_tr.arb`'ye anahtar + `@anahtar` açıklaması, `rc_en.arb`'ye İngilizcesini ekle → `flutter gen-l10n` → widget'ta `RcLocalizations.of(context).anahtar`. Widget'larda sabit metin yazılmaz.
- Uygulamalar `RcLocalizations.localizationsDelegates` ve `supportedLocales`'i (`[Locale('tr')]`) `MaterialApp`'e verir.

### Tema — `buildRcTheme(Brightness)`

- Material 3, `ColorScheme.fromSeed` (tohum `#1E6FD9`). Açık/koyu tema aynı fonksiyondan.

### Durum (`lib/src/state/`)

- **Bağımlılık noktaları** (uygulama ve testler `ProviderScope(overrides: …)` ile değiştirir): `pairedAgentStoreProvider` (varsayılan `SecurePairedAgentStore` — `flutter_secure_storage`; Android Keystore / Windows Kimlik Yöneticisi; anahtarlar `rc.pairedAgents.v1`, `rc.clientId.v1`, `rc.clientName.v1`; bozuk kayıt atlanır), `agentDiscoveryProvider` (varsayılan `BonsoirAgentDiscovery`), `agentGatewayProvider` (varsayılan `RcAgentGateway`, `rc_core` ile), `clientDescriptionProvider` (kumandanın platformu/sürümü ve varsayılan adı: Android'de "Telefonum", Windows'ta bilgisayar adı).
- **`clientNameProvider`** — kullanıcının verdiği ad (güvenli depoda) yoksa varsayılan; `set` boşlukları kırpar, boş adı reddeder, en fazla `kMaxClientNameLength` (64). **`clientIdentityProvider`** — her bağlantıda çağrılan kimlik üreticisi; `hello` (`deviceName`) ve eşleştirmede (`clientName`) güncel adı gönderir. `agentGatewayProvider` bunu kullanır.
- **`pairedAgentsProvider`** — `AsyncNotifier`: `add` (aynı `deviceId` varsa değiştirir) ve `remove`; her değişiklik önce depoya yazılır. mDNS'te eşleşmiş bir ajan **aynı parmak iziyle** farklı adres/portta görünürse (DHCP) o adres birincil olur, eskisi ek adres olarak kalır (`withPrimary`); parmak izi farklıysa dokunulmaz (sabitleme her bağlantıda yine uygulanır). `add` aynı `deviceId` **ve** parmak iziyle yeniden eşleştirmede eski adresleri korur (`mergeAddresses`); kimlik değiştiyse taşımaz. `promote(deviceId, address)` bağlanılan adresi birincil yapar.
- **`discoveredAgentsProvider`** — ağda bulunanlardan eşleşmiş olanları çıkarır.
- **`agentSessionProvider(deviceId)`** — `AsyncNotifier.autoDispose.family`: panel açıkken ajana **tek kalıcı bağlantı** (`AgentGateway.open` → `connectPaired` + `device.info` + `PcControl`). Panel kapanınca bağlantı kapatılır (`onDispose`). Bağlantı koparsa durum `AsyncError(RcConnectionClosedException)` olur; "Yeniden bağlan" `reconnect()` (= `invalidateSelf`). **Otomatik yeniden deneme kapalı** (`retry: null`): Riverpod 3 varsayılan olarak hatalı sağlayıcıyı yeniden dener; parmak izi uyuşmazlığında bu hem anlamsız hem de uyarıyı gizler. Panel sağlayıcılarının hepsi aynı kuralla.
- **`capabilitiesProvider(deviceId)`** — ilk `device.capabilities` sorgusu + `device.capabilitiesChanged` olayları (sorgu yanıtından önce olay geldiyse olay kazanır). Düğmelerin etkinliği ve "Oturum açık değil" / "Bu bilgisayarda kullanılamıyor" gerekçesi buradan.
- **`systemInfoProvider(deviceId)`** — yalnız dinleyen varken `kSystemInfoInterval` (3 sn) aralıkla `system.info` yoklar; önceki istek bitmeden yenisini göndermez. Panel kapanınca zamanlayıcı durur.
- **`powerStateProvider` / `audioProvider`** — `FutureProvider`; güç eylemlerinden sonra `ref.invalidate` ile yenilenir.
- **`processesProvider(deviceId)`** — açılışta, "Yenile" düğmesiyle ve sonlandırmadan sonra (`ref.invalidate`); yenilenirken eski liste görünür kalır.
- **Dosyalar (`files_providers.dart`, Faz 3):** `filePrefsStoreProvider` (varsayılan `SecureFilePrefsStore`, anahtar `rc.files.showHidden.v1.<deviceId>`; ayrı tutulur ki `PairedAgentStore` uygulayanlar değişmesin), `showHiddenProvider(deviceId)` (varsayılan kapalı), `fsRootsProvider(deviceId)`, `fsListingProvider((deviceId, path, showHidden))` — işlemlerden sonra `ref.invalidate`. `AgentSession` `fsRoots/fsList/fsMkdir/fsRename/fsDelete/fsJoin` ile `FsClient`'a iletir.
- **Aktarımlar (`transfers.dart`, Faz 3):** `transferGatewayProvider` (varsayılan `RcTransferGateway`: ajan başına bir `TransferClient`; `TransferHandle` ince katmanı testlerin sahte aktarım vermesi için), `downloadSinkProvider` (**uygulama vermek zorunda**: yarım dosya yeri ve bitince son yer — Android MediaStore, Windows İndirilenler; Task 10), `uploadSourceProvider` (varsayılan `FilePickerUploadSource`, `file_picker` 13). `transfersProvider` (`Notifier`, uygulama açıkken bellekte; panel kapansa da sürer): en fazla 2 eşzamanlı; durumlar `queued | running | paused | done | failed`. Bağlantı kopması / ajana ulaşılamama ve iptal → `paused` (yarım dosya ve `Transfer.etag` saklanır; "Devam et" aynı yarım dosyadan sürer); yükleme çakışması → `failed` + `conflict` ("Üzerine yaz" = `overwrite: true` ile yeniden, "Atla" = kaldır); diğer hatalar → `failed` ("Yeniden dene"). `remove` bitmemiş indirmenin yarım dosyasını siler; süren indirmede silme tutamacın `done`'u bitince yapılır (istemci iptalden sonra son parçayı yazıp dosyayı kapatır). ETag yarım dosyanın yanında `<yarım>.etag` dosyasında tutulur (ilk ilerlemede yazılır, bitince/kaldırınca silinir): uygulama kapanıp aynı dosya yeniden indirilince yarım dosya kararlı adıyla bulunur ve `If-Range` ile kaldığı yerden sürer. Yardımcılar: `uniqueFileName` (`ad (1).uzantı`; Kotlin kanalı aynı kuralı uygular), `partialFileName` (cihaz+yol+boyut+zaman → FNV-1a 64, `<16 hex>.rcdl`). İlerleme durumu en çok 100 ms'de bir güncellenir; `restarted` (dosya PC'de değişmiş) bildirimi gösterilir. İlerleme aboneliğinin iptali beklenmez (sahte zamanlayıcıda yayın akışı iptali takılıyordu).
- **`BonsoirAgentDiscovery`** — `_rcontrol._tcp`; bulunan hizmet çözülür, `toAgent` TXT'yi doğrular (`v=1`, `id`, 64 hex `fp`, adres, port); IPv4 adres tercih edilir. Keşif başlatılamazsa boş liste (elle ekleme çalışır).

### Ekranlar (`lib/src/screens/`)

- **`DevicesScreen({qrScanner})`** — "Eşleşmiş cihazlar" ve "Ağda bulunanlar" bölümleri; boşsa `devicesEmpty`. Bulunan cihaza dokunmak adresi dolu `AddDeviceScreen` açar; eşleşmişe dokunmak `DevicePanelScreen`. "Cihaz ekle" düğmesi (FAB). Menüde "Bu cihazın adı" (`showClientNameDialog`).
- **`AddDeviceScreen({qrScanner, initialHost, initialPort})`** — `QrScanner` verilmişse "QR kodu tara" (yalnız mobil). Elle: adres, port (1–65535), 6 haneli kod doğrulanır → `beginSas` → `showSasDialog` → eşleşen ajan kaydedilir. Meşgul göstergesi yalnız bağlantı kurulurken.
- **`showSasDialog`** — kodu "042 684" biçiminde gösterir; "Kodlar aynı" → "PC'de onay bekleniyor…" → ajan; "İptal" oturumu iptal eder (null).
- **`DevicePanelScreen(agent)`** (`screens/panel/`) — sekmeli cihaz paneli: Genel ve (ajan `process.list` sunuyorsa) İşlemler. Uygulama çubuğundaki "Cihazı kaldır" onay ister. Bağlantı hatası ekranı: ulaşılamıyor / zaman aşımı / bağlantı koptu → "Yeniden bağlan"; kimlik değişti veya eşleştirme iptal edilmiş → yeniden deneme yok, "Cihazı kaldır".
  - **Genel sekmesi** (`general_tab.dart`): bekleyen kapatma bandı ("İptal et" → `power.cancel`), cihaz bilgisi, güç, ses, sistem kartları. Android ajanında (`device.info.platform == 'android'`) bekleyen kapatma bandı yok, güç bölümünde desteklenmeyen düğmeler gizli (`PowerSection(hideUnsupported: true)`; "Kilitle" `power.lock` ile kalır) ve ses bölümünden sonra **Telefon** bölümü gelir. İşlemler sekmesi `process.list` olmadığı için zaten görünmez.
  - **Telefon** (`android_controls_section.dart`, Faz 4): `AndroidControlsSection(deviceId, caps)` — yedi global eylem düğmesi (Geri, Ana ekran, Son uygulamalar, Bildirimler, Hızlı ayarlar, Güç menüsü, Ekranı kilitle → `android.globalAction`); `android.globalAction` `no_permission` ise düğmeler kapalı + "Telefonda erişilebilirlik izni verilmedi". Ses akışı kaydırıcıları (`audioStreamsProvider`; bırakınca `audio.setStream`). Zil kipi `SegmentedButton` (Normal/Titreşim/Sessiz, `ringerModeProvider`); `reason: notification_policy` reddinde "Telefonda Rahatsız Etmeyin erişimi verilmedi", sonra kip yeniden okunur. Yetenek gerekçesi `capabilityReason`: `no_session` / `no_permission` ("Telefonda izin verilmedi") / desteklenmiyor. Sistem kartında Android pil sıcaklığı ve sağlığı (`batteryHealthLabel`) ile model satırı.
  - **Güç** (`power_section.dart`): kapat/yeniden başlat → onay penceresi (Hemen / 30 sn / 1 dk / 5 dk, "Açık uygulamaları zorla kapat" varsayılan kapalı); uyku/hazırda beklet → "telefondan uyandıramazsınız" uyarılı onay; oturumu kapat → zorla seçenekli onay; kilit onaysız. Her düğme yeteneğe göre etkin.
  - **Ses** (`audio_section.dart`): seviye kaydırıcısı (bırakınca `audio.set`), sessiz düğmesi, medya tuşları; oturum yoksa yalnız gerekçe.
  - **İşlemler** (`processes_tab.dart`): İşlemci/Bellek sıralaması (azalan), ad araması (`foldForSearch`: büyük/küçük harf ve Türkçe `İ/I/ı/i` duyarsız), onaylı "Sonlandır" (yalnız `process.kill` kullanılabilirken; listedeki ad da gönderilir, PID başka işleme geçtiyse ajan reddeder); korunan işlemde ajanın Türkçe mesajı gösterilir. Kabuk süreçlerinde (`isShellProcess`: `explorer.exe`, `dwm.exe`, büyük/küçük harf duyarsız) onay metni "Masaüstü ve görev çubuğu kapanır…" uyarısıdır (Faz 2 demosunda explorer.exe kapatılmıştı).
  - **Dosyalar** (`files_tab.dart`, Faz 3): yalnız `fs.read` kullanılabilirken. Kökler (`fsRootsProvider`; sürücüde boş/toplam alan; tür simgesi: sürücü, masaüstü, belgeler, indirilenler, DCIM/`pictures` → fotoğraf galerisi) → klasör (`fsListingProvider((deviceId, path, showHidden))`); "Üst klasör" düğmesi, sistem geri tuşu (`PopScope`) ve yol çubuğu (`pathCrumbs`: `C:\Users\ali` → `C:` › `Users` › `ali`; `/` ayırıcılı yollar da) ile geri dönüş. Sıralama `sortEntries`: klasörler (ve klasöre giden bağlar) önce; ad (Türkçe duyarsız) / boyut / tarih (büyükten küçüğe), eşitlikte ad. "Gizli dosyaları göster" (`showHiddenProvider`, cihaz başına `FilePrefsStore`'da). Kesilmiş listede (10 000) uyarı bandı. İzin yok / bulunamadı için ayrı mesaj. Yazma işlemleri (yeni klasör, öğe menüsü: yeniden adlandır, sil; uzun basma ile çoklu seçim + "Seçilenleri sil") yalnız `fs.write` varken. Dosyalarda menüde "İndir" (Task 9; `FilesTab(agent, caps)`).
  - **Dosya işlemleri** (`file_actions.dart`): `validateFileName` (boş, `\ / : * ? " < > |`, denetim karakterleri, `.`/`..`, sonda nokta/boşluk) — geçersiz adda pencere kapanmaz; `askFileName` uzantıdan önceki kısmı seçili açar. `deleteEntries(…, {recycle})`: onay → Geri Dönüşüm Kutusu; `RcNoSessionException` gelirse ikinci onay ("Kalıcı olarak silinecek") → `permanent: true`; ajan `fs.recycle` sunmuyorsa (`unsupported`, Android; ADR-0026) iki onay — "silinsin mi?" (geri dönüşüm yok açıklamasıyla) ve "Kalıcı olarak silinecek" — ardından geri dönüşüm denenmeden `permanent: true`; başarısız yollar nedenleriyle ("Erişim izni yok"…) listelenir.
  - **Aktarımlar** (`transfers_sheet.dart`): Dosyalar araç çubuğunda "Aktarımlar" düğmesi (bekleyen+süren sayısı rozetle) alt sayfayı açar; satırda yön, ad, durum · aktarılan/toplam, hata/çakışma/yeniden başlama/kaydedilen yer, ilerleme çubuğu ve duruma göre İptal / Devam et / Kaldır / Yeniden dene / Üzerine yaz / Atla; "Bitenleri temizle". Dosya menüsündeki "İndir" (yalnız dosyalarda, `fs.read` yeterli) ve "Yükle" (`fs.write`; seçilenler geçerli klasöre) kuyruğa ekler.
  - **Sistem** (`system_cards.dart`): işlemci (`%12 · model · 16 çekirdek`; Android'de yüzde `null` → "—" ve çubuk yok, boş model yazılmaz), bellek, diskler, ağ hızı, açık kalma süresi, pil, etkin pencere. Biçimlendirme `format.dart`: 1024 tabanlı, ondalık virgül (`12,0 GB`).
- **Ortak panel parçaları** (`panel_common.dart`): `PanelSection` (başlıklı kart), `confirmDialog` (onay penceresi, onaylanırsa true), `runAction` (eylemi çalıştırır; başarıda isteğe bağlı bilgi mesajı, hatada `describeActionError` ile Türkçe açıklama).
- **"Bu cihaz"** (`screens/this_device/`, Faz 4'te desktop-app'ten taşındı; telefon ve PC ortak):
  - **`AdminGateway`** — bu cihazın ajanının yönetim kanalı (`startPairing`, `cancelPairing`, `decide`, `listDevices`, `revoke`, `events`; Faz 5: `settings()` → `AgentSettings?` — null ise ayar satırı gizli — ve `setElevationMethod`). **`adminGatewayProvider`** (`FutureProvider`, otomatik yeniden deneme yok) uygulamada `overrideWith` ile verilir: desktop yerel servis (`RcAdminGateway`), mobil platform kanalı (`ChannelAdminGateway`); verilmezse hata. **`pairedClientsProvider`** — `admin.devices.list`.
  - **`ThisDeviceScreen({status})`** — kısa durum (`status` ya da PC'de hizmet durumu ve eşleşmiş kumanda sayısı), "Yeni cihaz eşleştir" → `startPairing` → `PairingOfferCard`, "Erişim ayarları" satırı. Hizmete ulaşılamazsa `ServiceError`. Eşleşme olaylarını `PairingHost` dinler.
  - **`AccessSettings({header})`** (`screens/settings/access_settings.dart`, Faz 9) — erişim ayarlarının tek yeri: eşleşmiş kumandalar (onaylı iptal), "Eşleştir"; `agentSettingsProvider` null değilse yönetici onayı yöntemi, Ctrl+Alt+Del ve gösterge gizleme (ADR-0029, ADR-0035). Değer ajan kaydedince değişir; kaydedemezse eski değer kalır ve neden bildirilir.
  - **`PairingOfferCard`** — QR (`qr_flutter`, beyaz zemin: koyu temada da okunur), "042 684" biçiminde kod, saniyelik geri sayım; süre dolunca kart kapanır. "Eşleştirmeyi durdur" → `cancelPairing`.
- **`showClientNameDialog`** (`client_name_dialog.dart`) — "Bu cihazın adı": mevcut adla dolu metin kutusu; kaydet `clientNameProvider.set` (boş ad kabul edilmez, en fazla 64 karakter).
- **`runAction`** eylem başarılıysa true döner; bekleyen kapatma iptali yalnız başarıda "iptal edildi" / "iptal edilecek yok" der (hatada yalnız hata mesajı).
- **`describeError(l10n, e)`** (`error_text.dart`) — tüm `rc_core` hatalarının "ne oldu + ne yapılmalı" Türkçe metni (tek yer). `RcClientException` mühürlü: eşleme kapsamlı `switch`, yeni hata türü metinsiz derlenmez; her `RcErrorCode` için metin var (`test/error_text_test.dart` bütün türleri/kodları dener, ham döküm ve tek cümle kabul etmez). Eşleştirme dışı bağlam: `unauthorized` → "eşleşme kaldırılmış", `unavailable` → "şu an yapılamıyor" (`no_session` → oturum yok). **`describePairingError`** — eşleştirme ekranları (`add_device_screen`, `sas_dialog`): `unauthorized` → kod yanlış/reddedildi, `unavailable` → meşgul. **`describeActionError`** — panel eylemlerinde ajanın Türkçe açıklaması yalnız kullanıcıya yönelik kodlarda (`permission_denied`, `not_found`, `conflict`, `unavailable`, `internal`) gösterilir (ör. "Bu konuma erişim yasak"); teknik kodlarda (`invalid_params`, `unknown_method`, `invalid_message`, `unsupported_version`) kendi metnimiz. Ekran (`describeScreenError`), onay (`describeElevationError`) ve dosya listesi eşlemeleri özel durumları ayırıp bunlara düşer.

### Ekran girişi eşleme (`lib/src/screen/input/`, Faz 5)
Saf Dart (widget yok); ekran görünümü (Task 12) olayları buraya verir, çıkanı `input` DataChannel'ına JSON olarak yazar.
- `InputEvent` → `toJson()` §10 biçimi: `InputMove(x, y)`, `InputButton(PcButton, down)`, `InputWheel(dx, dy)`, `InputKey(code, down)`, `InputText(s)`, `InputReleaseAll`. Adlar Flutter'ın `KeyEvent`/`TextInput`/`TargetPlatform` türleriyle çakışmasın diye `Input` önekli; hedef enum'u `ScreenTarget {windows, android}`.
- `InputMapper.setViewport(alan, video)`: video alana `contain` sığdırılır (`videoRect`); `normalize` video dışında null. `mapperFor(ControllerKind, ScreenTarget, {touchMode})`: Windows hedefi için dokunma → `TouchToPcMapper`, işaretçi → `PointerToPcMapper`; Android hedefi null (Faz 6/8).
- `TouchToPcMapper` (`down/move/up(id, konum, zaman)`, uzun basma için `tick(zaman)`): **doğrudan** — kısa dokunuş konumda sol tıklama, kımıldamadan ≥ 500 ms sağ tıklama (bir kez), 8 px'ten sonra sol basılı sürükleme, video dışında başlayan dokunuş yok sayılır; **touchpad** — imleç kumandada (0,5; 0,5'ten), hareket × 1,5 / alan boyutu göreli ve 0–1'e sıkışık, kısa dokunuş (≤ 300 ms) imleçte sol tıklama, iki parmak dokunuş sağ tıklama, 300 ms içinde ikinci dokunup sürükleme sol basılı sürükleme. İki kipte iki parmak kaydırma: ortalama konum her 24 px'te bir çentik (120; parmak aşağı → `dy` +, içerik parmakla kayar); ikinci parmak gelince basılı sol düğme bırakılır.
- `PointerToPcMapper`: `move` (video dışı gönderilmez), `button`, `scroll(delta)` — Flutter pikseli × 1,2 (100 px = 120), `dy` işareti ters; çentik altı birikir.
- `kW3cCodes` / `w3cCode(PhysicalKeyboardKey)`: ajanın tuş tablosuyla aynı 116 tuş (26 harf, 10 rakam, 10 numpad rakamı, F1–F24, 46 özel); tabloda olmayan tuş null (gönderilmez).
- Test: `test/screen_input_test.dart` (dokunma kipleri, letterbox, tuşlar, `protocol/vectors/input/*.json` ile aynı kodlama).

### Ekran yayını ve uzaktan kontrol (`lib/src/screen/`, Faz 5)
- `AgentSession.screen*` (`screenMonitors/Start/Answer/Configure/Elevate/Stop`, `screenEvents`) → `rc_core` `ScreenClient`.
- `ScreenPeer` (soyut): `answer(teklif)` → cevap SDP (trickle yok, aday toplama ≤ 3 sn), `view()`, `send(InputEvent)`, `stats` (saniyede bir `ScreenStats{fps, latencyMs}`), `state` (`PeerState`), `close`. Gerçeği `WebRtcScreenPeer` (`flutter_webrtc`; ICE sunucusu yok; `input` DataChannel'ı ajan açar; video `contain`). `screenPeerFactoryProvider` testte sahtesiyle değişir. `latencyMs(...)` = RTT/2 + titreşim tamponu/kare + çözme/kare — yakalama ve kodlama dahil değil.
- `screenSessionProvider(deviceId)` (`ScreenSessionNotifier`, autoDispose): evreler `idle → connecting → live → stopped/error`; `start` (teklif → eş cevabı → `screen.answer`; teklif geldiğinde görünüm kapanmışsa `screen.stop`), `configure`, `elevate` (hata çağırana fırlar), `dismissElevation`, `send`, `stop([neden])` (önce `ReleaseAll`, sonra `screen.stop`). Olaylar: `screen.stopped` → `stopped` (ajana `stop` gönderilmez); `desktopChanged` → `secure`; `elevationRequired` → `elevation` (onaylıysa yok sayılır); `elevated` → `approved`. Eş `failed/closed` → `ice` nedeniyle durur.
- `ScreenTab` (panelde yalnız `screen.view` `available` ise; Genel'den sonra): birden çok monitör varsa seçim, kalite (Düşük/Orta/Yüksek), "Yönetici olarak bağlan" anahtarı (ADR-0029: `hideIndicator`; onay penceresi `admin_session` isteğiyle kendiliğinden açılır, onaydan sonra "PC'deki gösterge kapatıldı"; PC izin vermiyorsa açıklayıcı hata), "Yayını başlat" → `ScreenViewScreen` (tam ekran); dönünce durma nedeni metni (`describeStopReason`).
- `ScreenViewScreen`: üst çubuk (monitör, kalite, Doğrudan/Touchpad, klavye, tam ekran, "30 fps · 42 ms", Durdur); **tam ekranda** sistem çubukları gizlenir (`SystemUiMode.immersiveSticky`, çıkışta ve görünüm kapanınca `edgeToEdge`), video bütün alanı kaplar, üst çubuk yerine sağ üstte yarı saydam "Menü" düğmesi (kapalıyken istatistikleri de gösterir; dokununca üst çubuk videonun üstünde açılır), alttaki özel tuş çubuğu kalır; `Listener` dokunmayı `TouchToPcMapper`'a (uzun basma için 100 ms tik), fare/kalemi `PointerToPcMapper`'a verir; donanım klavyesi `w3cCode` ile; `SpecialKeysBar` + `StickyModifiers` (tek dokunuş: bir sonraki tuş; 350 ms içinde çift: kilit, tuş PC'de basılı kalır); gizli `TextField` (görünmez yer tutucu karakterle: metin → `InputText` 64 karakterlik parçalar, silme → `Backspace`, satır sonu → `Enter`; değiştirici etkinken tek harf/rakam `KeyX`/`DigitN` kısayolu). Güvenli masaüstü + onaysız → video yerine açıklama ve "Onay ver". `elevationRequired` ilk gelişte onay penceresini kendisi açar, sonrakilerde bant. `AppLifecycleState.paused` → `ReleaseAll` + `stop('paused')`.
- `showElevationDialog`: `password` (gizli alan, hata metinleri: kalan deneme / "4 dk 40 sn" kilit / reddedildi / zaman aşımı; alan kapanınca temizlenir) veya `prompt` (60 sn geri sayım, `screen.elevate` sonucu bekler). Vazgeçme/ret → bant "Yönetici kontrolü için onay gerekli · <neden>".
- Test: `test/screen_view_test.dart` (sahte `FakeScreenPeer` ve `FakeAgentSession` ekran metotları).

### Uygulamalar (Faz 10)
- `state/clipboard_sync.dart` (ADR-0043): `ClipboardSync` panoyu `clipboardDevicesProvider`'daki cihazlarla iki yönlü eşitler; kabuklar açık tutar. Karşıdan `clipboardChanges` gelince metni çeker, buradaki kopyalamayı (telefonda `LocalClipboard.changes`/`mark`, PC'de `admin.clipboard.changed`) gönderir. İşler sırayladır; gizli işaretli metin aktarılmaz; durum (`clipboardSyncStatusProvider`) metin taşımaz. Oturumları açık tutar ve ilk açılışın hatasını yeniden dener (telefonda yalnız öndeyken).
- `screens/device/clipboard_box.dart`: **Pano** kutusu; cihaz başına anahtar (`AppPrefs.clipboardOff`) ve son aktarım. `hasClipboard` false ise (Faz 11 öncesi ajan) görünmez.
- `screens/settings/pad_driver_settings.dart` (ADR-0044): yalnız PC'de kol sürücüsünü kurma; `DesktopShell.padDriverStatus`/`installPadDriver`.
- `backgroundDevicesProvider` (`notification_mirror.dart`): pencere kapalıyken de bağlı kalınan telefonlar (bildirim ya da pano); boş değilse uygulama saat yanında kalır.
- `state/local_clipboard.dart` (Faz 11): bu cihazın panosu. `LocalClipboard.read({allowSensitive})` → `ClipboardContent`, `write` → sistem kendisi bildiriyorsa true. `ChannelLocalClipboard` iki uygulamada da `rc/clipboard` kanalını kullanır; 3 sn'de yanıt gelmezse `LocalClipboardException('busy')`.
- `state/apps_providers.dart`: `windowsProvider` (3 sn, yalnız görünürken), `appsProvider` (Türkçe sıralı; `ready: false` iken 1 sn'de bir yeniden sorar, yenilemede eski liste kalır), `appIconsProvider` (görünen satırlar ister; 24'lük parçalar, son istenen önce, gelmeyen bir kez yinelenir), `launchGuardProvider` (2 sn çift açma koruması), `pinnedOf`, `compareTurkish`. `state/poll.dart` `pollWhileVisible`: sistem bilgisiyle ortak yoklama.
- `screens/device/app_actions.dart` `AppActions`: açma, geçiş, kapatma (1,5 sn sonra denetler), sabitleme; bildirimler. `apps_page.dart` `AppsPage(dense)`: arama, Açık, Sabitlenenler, Tüm uygulamalar; `AppIcon`, `CompactAppRow` (PC Genel bakış kutusu `_AppsBox`).
- `AppPrefs.pinnedApps`: deviceId → kimlikler; cihaz kaldırılınca silinir.

### Oyun kolu (Faz 13, ADR-0040) — `gamepad/`
- `PadLayout` (`pad_layout.dart`): hazır profiller ve kullanıcının düzenleri. Yerler güvenli alanın oranı, ölçüler 760×360 tuvale göredir; `rects(Size)` en az 44 birimlik, ekrandan taşmayan alanları verir. Kullanıcınınkiler `AppPrefs.padLayouts`'ta; bozuk kayıt atlanır.
- `PadInput`: dokunma ve hareketten `PadReport` üretir; arayüzden bağımsızdır. Eğme yalnız `usesTilt`, jiroskop yalnız `usesGyro` profillerinde.
- `gamepadSessionProvider(deviceId)`: kolun ömrü. `PadSender` değişimi hemen, iki kez daha ve en geç 100 ms'de bir yollar; `PadVibrator` titreşimi 500 ms haber gelmezse durdurur. WebRTC koparsa 1 sn arayla en çok 5 kez, kontrol bağlantısı koparsa bağlantı dönünce yeniden açılır.
- `GamepadScreen`: yatay tam ekran; arka planda kol PC'den çıkar, dönünce açılır. Geri tuşu önce menüyü açar. Çizim `PadPainter`'dadır, yalnız o katman yenilenir.
- `LayoutEditorScreen` / `PadEditor`: tuval oyundaki alanın küçültülmüşüdür; parçalar sürüklenerek ya da düğmelerle taşınır.
- `PadDevice`: algılayıcı, titreşim ve ekranı açık tutma (`rc/gamepad`, `rc/gamepad/motion`).
- `DeviceSection.gamepad` yalnız telefondaki kumandada (`SectionDef.phoneOnly`).

### Bluetooth ile kumanda (Faz 14, ADR-0041) — `bluetooth_input/`

Telefon bilgisayara sıradan Bluetooth klavye, fare ve kol olur; ajan ve ağ gerekmez.

- `hid_reports.dart`: tek HID tanımı (klavye 1, fare 2, kol 3) ve rapor baytları. Bilgisayar tanımı saklayabilir: değişirse yeniden eşleme gerekebilir. `hidIdle` bütün tuşların bırakılmış hâlidir ve Android tarafına da verilir.
- `key_layouts.dart`: Türkçe Q ve İngilizce (ABD) karakter → tuş tabloları. HID harf değil tuş gönderir; ölü tuşlar (`^`, `~`…) iki basımdır.
- `bt_sender.dart` (`BtSender`): tek sıra, raporlar arası 10 ms. Bekleyen hareketler birleşir, düğme değişimi atlanmaz; rapor üç kez gitmezse `onStuck` bağlantıyı kestirir. Bilgisayarda Caps Lock açıksa harflerde Shift ters çevrilir. Metin günlüğe yazılmaz.
- `bt_touchpad.dart` (`BtTouchpad`): parmak → göreli fare (dokunma, iki parmak, kaydırma, sürükleme).
- `bt_device.dart` (`BtInputDevice`): Android kanalı ve durumu; PC'de sağlayıcı null'dır.
- `bt_input_session.dart`: `btInputProvider` (`BtInputSession`, sayfa açıkken yaşar): cihazı açar, durumu izler, `BtSender`'ı bağlantıyla açıp kapatır, bağlanılan bilgisayarı `AppPrefs.btHost`'a yazar; rapor gitmezse bağlantıyı keser, kapanınca kaydı siler. `btPadProvider` (`BtPadLink`): kol ekranının Bluetooth bağlantısı.
- `screens/bluetooth_input_page.dart` (`BluetoothInputPage`): Cihazlar sayfasından açılır; giriş yalnız `btInputDeviceProvider` varsa görünür. Bağlı değilken durum kutusu ve eşlenmiş bilgisayarlar, bağlıyken Fare, Klavye, Kol sekmeleri. Sekme değişince her şey bırakılır. Yazı alanı yazılanı tutmaz ve klavye öğrenmesi kapalıdır.
- Kol yüzeyi ortaktır: `GamepadScreen(deviceId:)` Wi-Fi, `GamepadScreen.bluetooth` Bluetooth; ikisi de `PadLink` sürer. Düzen listesi `PadLayoutPicker`, seçili düzen `selectedPadLayoutProvider`.
- `AppPrefs.btKeyLayout`: bilgisayarın klavye düzeni (varsayılan Türkçe Q).

### Bildirim yansıtma (Faz 12, ADR-0039)

Yalnız PC'deki kumandada (`desktopTrayProvider` verilmişse) vardır; telefon başına kapalı başlar (`AppPrefs.mirrorDevices`).

- **`notificationsProvider(deviceId)`** (`state/notification_mirror.dart`): izlendiği sürece `agentSessionProvider`'ı ayakta tutar (cihaz sayfasıyla aynı bağlantı), önce abone olur, sonra listeyi ister; liste beklenirken gelen olay listeden günceldir. Yetenek `available` olunca yeniden abone olur. Geçici hatada ADR-0034 aralıklarıyla **"Otomatik yeniden bağlan" kapalıyken ve ilk açılışta da** dener; kalıcı hatada durur. İçerik yalnız bellektedir.
- **Uyarı kuralı:** ilk listedekiler ve `silent` olanlar uyarmaz; kopukluktan sonra yalnız önceden bilinmeyenler uyarır; `NotificationAlerts` ilkini hemen, `kAlertGap` içindekileri tek uyarıda gösterir; pencere öndeyken bakılan telefonun listesi uyarmaz. `hideNotificationContent` açıksa yalnız uygulama adı görünür.
- **`notificationMirrorProvider`** `PcShell`'de izlenir: açık telefonları bağlı tutar, `DesktopTray.setActive` ile simgeyi açıp kapatır, uyarıya tıklanınca telefonun **Bildirimler** bölümünü açar.
- **`NotificationsPage`**: anahtar, açık bildirimler, **Kapat**; anahtar kapalıyken telefondan içerik istenmez. Bölüm `SectionDef.pcOnly` olduğundan telefondaki kumandada görünmez. Ayarlar → Uygulama'da `NotificationSettingsGroup` (içeriği gizle, Windows açılınca başlat).

### Gelen arama (2.3.0, ADR-0060)

Yalnız PC'deki kumandada vardır (`desktopTrayProvider`). Telefon paylaşıyorsa gösterilir; telefon başına `AppPrefs.callsOff` ile kapatılır.

- **`incomingCallsProvider(deviceId)`** (`state/incoming_calls.dart`): yetenek `available` olunca abone olur, çalan aramaları tutar, bağlantı kopunca boşaltır. Pencere önde değilse Windows uyarısı çıkarır (arama başına bir kez), arama kalmayınca `DesktopTray.clear` ile kaldırır.
- **`AppPrefs.callDevices`:** aramaları paylaştığı öğrenilen telefonlar. `backgroundDevicesProvider`'a girer: pencere kapalıyken de bağlı kalınır ve kopunca yeniden denenir. Paylaştığı bilinmeyen telefona yalnız arama için bağlanılmaz (`callDevicesProvider`).
- **`IncomingCallBar`** (`shell/incoming_call_bar.dart`): `PcShell` kök `Overlay`'e ekler; üstte tam sayfa ya da uzak ekran varken de görünür. **Sustur** ve **Gizle**.

### Telefon kamerası (2.4, ADR-0061)

- **`cameraSessionProvider(deviceId)`** (`camera/camera_session.dart`): görüntüyü başlatır, ayarlar, durdurur; `CameraViewState` (`idle`, `connecting`, `live`, `stopped`, `error`). Yetenek `available` olmadan başlamaz: kamerayı telefon açar.
- **`CameraPage`** (`screens/device/camera_page.dart`): görüntü, ön/arka, çözünürlük, döndürme; kamera kapalıyken telefonda yapılacak adımlar.
- **`VirtualCamera`** (`camera/virtual_camera.dart`): `virtualCameraProvider` yalnız Windows uygulamasında doludur. `AppPrefs.cameraEverywhere` (varsayılan kapalı) açıkken oturum canlı olunca görüntü izi sanal kameraya verilir; bağlantı kapanmadan önce bırakılır. Açılamaması uygulamadaki görüntüyü etkilemez (`SharedCamera`). Aynı anda tek telefon gösterilir: ikincisi öncekinin yerini alır, kapanınca geri verir.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 7 | Paket oluşturuldu: tema, Türkçe l10n, DevicesScreen |
| 2026-12-11 | Faz 1 / Task 11 | Riverpod durumu, güvenli depo, mDNS keşfi, cihaz ekleme/SAS/ayrıntı ekranları |
| 2026-12-11 | Faz 1 / Task 13 | "Bu cihaz" ekranının Türkçe metinleri (ARB) |
| 2026-12-11 | Faz 1 / Son inceleme | Eşleşmiş ajanın adresi mDNS'ten (aynı parmak iziyle) güncellenir |
| 2026-12-11 | Faz 2 / Task 9 | Cihaz paneli: kalıcı oturum, yetenekler, güç onayları, bekleyen kapatma bandı, ses, sistem kartları; DeviceDetailScreen kaldırıldı |
| 2026-12-11 | Faz 2 / Task 10 | İşlemler sekmesi (sıralama, Türkçe duyarsız arama, onaylı sonlandırma); "Bu cihazın adı" ayarı ve clientIdentityProvider |
| 2026-12-11 | Faz 2 / Son inceleme | Sonlandırmada ad gönderilir; başarısız iptalde yanıltıcı mesaj yok |
| 2026-12-15 | Faz 2 / Doküman tamamlama | `panel_common.dart` ve `client_name_dialog.dart` açıklamaları eklendi |
| 2026-12-16 | Faz 3 / Task 8 | Dosyalar sekmesi (gezinme, yol çubuğu, sıralama, gizliler, yeni klasör, ad değiştirme, onaylı/kalıcı/çoklu silme); `FilePrefsStore`, `AgentSession.fs*` |
| 2026-12-16 | Faz 3 / Task 9 | Aktarım kuyruğu (2 eşzamanlı, duraklatma/devam, çakışma), aktarım sayfası, İndir/Yükle; `file_picker` |
| 2026-12-16 | Faz 3 / Task 10 | `uniqueFileName`, `partialFileName` |
| 2026-12-16 | Faz 3 / Task 11 | Kabuk süreçleri için ek sonlandırma uyarısı |
| 2026-12-16 | Faz 3 / Son inceleme | ETag yan dosyası: uygulama yeniden açılınca indirme devam eder |
| 2026-12-17 | Faz 4 / Task 11 | "Bu cihaz" ekranı (`ThisDeviceScreen({header})`, `AdminGateway`, `adminGatewayProvider`, `pairedClientsProvider`) desktop-app'ten taşındı; `qr_flutter` |
| 2026-12-17 | Faz 4 / Task 12 | CPU yüzdesi yokken "—" (`cpuCores`; `cpuDetail` kalktı), `pictures` kök simgesi; Task 11'de eklenen mobil ajan/izin metinleri (`agentSwitchTitle`, `agentRunning`, `agentStopped`, `permissionsTitle`, `perm*`) |
| 2026-12-17 | Faz 4 / Task 13 | Android kumanda paneli (`AndroidControlsSection`, `audioStreamsProvider`, `ringerModeProvider`, `AgentSession` Android metotları), `PowerSection(hideUnsupported)`, `no_permission` gerekçesi, pil sıcaklığı/sağlığı ve model; `fs.recycle` yoksa doğrudan kalıcı silme (Task 14'te ADR-0026'ya göre iki onaylı); kaldırılan süren indirmenin yarım dosyası tutamaç bitince silinir |
| 2026-12-18 | Faz 5 / Task 11 | Giriş eşleme katmanı (`lib/src/screen/input/`): `InputEvent` (§10), `mapperFor`, `TouchToPcMapper` (doğrudan / touchpad), `PointerToPcMapper`, `kW3cCodes` / `w3cCode` |
| 2026-12-18 | Faz 5 / Task 12 | Ekran yayını: `AgentSession.screen*`, `ScreenPeer` / `WebRtcScreenPeer` (`flutter_webrtc`), `screenSessionProvider`, Ekran sekmesi, `ScreenViewScreen`, özel tuş çubuğu, yönetici onayı penceresi, istatistikler |
| 2026-12-18 | Faz 5 / Task 13 | "Bu cihaz"da yönetici kontrolü onay yöntemi ayarı (`AdminGateway.settings/setElevationMethod`) |
| 2026-12-18 | Faz 5 / Son inceleme | Başlatma sürerken görünümden çıkılırsa geç gelen yayın durdurulur |
| 2026-12-18 | Faz 5 / Demo sonrası | Ekran görünümünde tam ekran (sistem çubukları gizli, menü düğmesi, tuş çubuğu kalır) |
| 2026-12-18 | Faz 5 / ADR-0029 | "Yönetici olarak bağlan" (Ekran sekmesi) ve "Bu cihaz"da göstergeyi gizleme izni; `AdminGateway.setAllowHiddenIndicator` |
| 2026-12-18 | Faz 6 / Task 9 | ARB: `screenShareSection`, `keepSharing`, `keepSharingHint`, `autoConsent`, `autoConsentHint`, `autoConsentNeedsAccessibility`, `screenSettingSaveFailed` |
| 2026-12-18 | Faz 6 / Task 10 | Android hedefli ekran: `ScreenViewState.consentPending/consentAuto`, `ScreenResized` → teklif boyutu; `AndroidSideBar` (Geri/Ana ekran/Son uygulamalar/Bildirimler/Kilitle); yazdırılabilir tuş → `InputText`; özel tuş çubuğu, dokunma kipi, monitör ve "Yönetici olarak bağlan" Android'de gizli; `TouchToAndroidMapper` (uzun basma sağ tık olmaz); `consent_denied`/`consent_timeout`/`projection_revoked` metinleri |
| 2026-12-21 | Faz 7 / Task 2 | `TouchToPcMapper.cancel()` (süren sürüklemenin sol düğmesini bırakır, durumu sıfırlar) ve `idle`; ekran görünümü kip değişince, Durdur'da ve uygulama arka plana geçince `cancel()` gönderir |
| 2026-12-21 | Faz 7 / Task 3, 6 | `rcAppVersion` (`hello` sürümü). `state/reconnect.dart`: `reconnectDelay`, `isTransient`, `linkStatusProvider` (deneme sayısı), `reconnectDelayProvider`; `AgentSessionNotifier` kopunca kendiliğinden yeniden bağlanır (`retryNow`), durum son oturumda kalır, yeni oturumda önce `state` sonra şerit güncellenir ve `TransfersNotifier.resumeInterrupted` çağrılır. Panel: `_ReconnectBanner`, `AppLifecycleListener` (ön plana dönüş). Ekran: `ScreenPhase.interrupted`, `ScreenViewState.resumed`, `restart()`. Aktarım: `TransferItem.interrupted`/`autoResumed` |
| 2026-12-21 | Faz 7 / Task 7–8 sonrası | `error_text.dart`: kapsamlı eşleme, `describePairingError`, kullanıcıya yönelik kodlarda ajan açıklaması. Çoklu adres: `state/open_any_address.dart` (`openAnyAddress` bütün adresleri aynı anda dener, ilk açılan kazanır, geç açılanlar kapanır; hepsi başarısızsa birincilin hatası); `AgentSessionNotifier._open` açılan adres birincil değilse `promote` eder; `DevicePanelScreen` ve `TransfersNotifier._agentOf` ajanın güncel kaydını kullanır |
| 2026-12-21 | Faz 7 / inceleme | `ScreenSessionNotifier`: başlatma kuşağı (`_gen`; kopma ve `_finish` süren denemeyi geçersiz kılar), `_startWithRetry` (kopma sonrası başlatmada `busy` için `kScreenBusyRetry` 2 sn arayla `kScreenBusyRetryFor` 20 sn). `TransfersNotifier._scheduleAutoResume`: bağlantı ayaktayken kopma yüzünden duraklayan aktarım `transferAutoResumeDelayProvider` (2 sn) sonra bir kez sürer; yeniden bağlanma sürüyorsa `resumeInterrupted`'a bırakılır |
| 2026-12-22 | Faz 8 / Task 4 | `kScanCodes` (ham scancode → W3C kodu, `protocol/vectors/scan_codes.json` ile ortak), `CaptureKeys` (yakalanan tuşlar; tek başına sağ Ctrl ve Ctrl+Alt+Shift+K bırakır, sağ Ctrl + tuş/fare normal gider), `PcButton.back/forward` |
| 2026-12-22 | Faz 8 / Task 6 | `DesktopShell` arayüzü ve `desktopShellProvider` (telefonda null) |
| 2026-12-22 | Faz 8 / Task 7 | `ScreenViewScreen` klavye yakalama: Windows hedefinde görüntüye fareyle tıklayınca ya da tam ekranda `DesktopShell.startCapture`; sağ Ctrl, pencere/odak kaybı, kopma, onaysız güvenli masaüstü ve onay penceresi (açılmadan önce) bitirir ve `releaseAll` gönderir. Yakalarken yerel imleç gizli, Flutter tuşları gönderilmez |
| 2026-12-22 | Faz 8 / Task 8 | `screen/screen_top_bar.dart` (`ScreenTopBar`, `ScreenViewScreen`'den ayrıldı): PC'den PC'ye yakalama, kilitle ve Ctrl+Alt+Del düğmeleri; özel tuş çubuğu ve dokunmatik düğmeler gizli. Tam ekranda pencere gerçekten yayılır, çubuk imleç üst kenardayken açılır. `describeSasError`, "Bu cihaz"da `setAllowSas` anahtarı |
| 2026-12-22 | Faz 8 / Task 9 | `localDeviceIdProvider`: PC, bulunan cihazlarda kendini listelemez; eşleşmiş kendi PC'sinde "Yayını başlat" kapalıdır |
| 2026-12-22 | Faz 8 / inceleme | PC tam ekranında görüntü yokken üst çubuk hep açık; dokunmatik yüzey kaydırması (`PointerPanZoom`) tekerleğe çevrilir; yakalama başlarken basılı değiştiriciler yeniden gönderilir |
| 2026-12-22 | Faz 9 / Task 1 | Beş temalı `RcColors`/`rcPalette`, `buildRcTheme(mod, tema)`, gömülü Manrope ve lisans kaydı |
| 2026-12-22 | Faz 9 / Task 2 | `AppPrefs` (tek JSON kaydı `rc.appPrefs.v1`), `loadAppPrefs` (bozuk/yanıtsız depoda varsayılan), `appPrefsProvider.change` (sıralı yazma, hatada geri alma); ortak kök `RcApp` ve `runRcApp` |
| 2026-12-22 | Faz 9 / Task 3 | `PairedAgentsNotifier` değişiklikleri tek sıradan geçer (yarış kaybı yok); `setInfo`, `rename`, `addAddress`, `removeAddress`; `openSessionsProvider`, `presenceProvider`; `discovery` kapalıyken mDNS dinlenmez |
| 2026-12-22 | Faz 9 / Task 4 | `nav/nav_state.dart` (tek gezinme durumu, geri sırası, açılış cihazı) ve `nav/device_sections.dart` (tek bölüm listesi, `visibleSections`) |
| 2026-12-22 | Faz 9 / Task 5 | `widgets/` (`RcBox`, `StatusDot`, `PageFrame`, `SettingsGroup` ve satırları, `saveSetting`), `screens/transfers_page.dart` (bütün cihazların aktarımları), `shell/pairing_host.dart` (eşleştirme onayı kabuğun kökünde; `pairingOfferProvider`) |
| 2026-12-22 | Faz 9 / Task 6 | `screens/settings/{settings_page,look_settings}.dart` (dar ve geniş Ayarlar; mod ve tema, `savePref`), `widgets/side_item.dart` |
| 2026-12-22 | Faz 9 / Task 7 | `screens/device/{device_page,phone_overview,screen_hero,device_info_card}.dart` (kutulu cihaz sayfası), `shell/{phone_shell,phone_menu,lazy_stack}.dart` (alt menü, parmağı izleyen tam ekran menü); `DevicePanelScreen` ve `GeneralTab` kalktı; Dosyalar geri tuşunu gezinme durumundan alır; sistem bilgisi görünmeyen sayfada yoklanmaz |
| 2026-12-22 | Faz 9 / Task 8 | `shell/pc_shell.dart` (kapanabilen yan menü, `Ctrl+B`, 900 px altında üstte açılır), `screens/device/{pc_overview,process_table}.dart` (canlı kutular, sıralanan tablo); güç eylemleri `powerItems` ile iki görünümde ortak; `filesOpenAtProvider` klasör kısayolu |
| 2026-12-22 | Faz 9 / Task 9 | `screens/devices_screen.dart` kutulu (`DeviceCard`: tür, durum, Ekran/Dosyalar kısayolu); `screens/settings/{app_settings,connection_settings}.dart`; `state/network_info.dart` (`meteredProvider`, `mobileDataAskProvider`, `localAddressesProvider`, `localPortProvider`); aktarımlar ölçülü ağda onaysız başlamaz ve kendiliğinden sürmez; otomatik yeniden bağlanma kapatılabilir |
| 2026-12-22 | Faz 9 / Task 10 | `screens/settings/{screen_settings,device_settings,address_dialog}.dart`; ekran sekmesi ve görünüm tercihleri (`qualityFor`, tam ekran başlatma, yayın bilgisi, dokunma şekli) okur; üst çubuk `hero` renginde; cihaz sayfasındaki çöp kutusu yerine "Cihaz ayarları" |
| 2026-12-22 | Faz 9 / Task 11 | `AccessSettings`, `agentSettingsProvider`, `ServiceError`; `ThisDeviceScreen` durum ve eşleştirmeye indi; `localPortProvider` portu ajandan okur; `PairedClientsList` kaldırıldı |
| 2026-12-22 | Faz 9 / Task 12 | `AboutSettings`, `HelpPage`; `DesktopShell.canExportLogs`, `exportLogs`, `showInFolder` ve `LogExportResult` |
| 2026-12-22 | Faz 9 / Task 13 | `a11y_test`, `a11y_layout_test` (karşıtlık, dokunma alanı, etiket, taşma, klavye, sabit renk taraması) ve `test/golden`; cihaz ekleme kutulu; bağlantı düğmeleri `onSelected` renginde, odak rengi belirgin; büyük yazıda seçenekler liste olur |
| 2026-12-22 | Faz 9 / Task 14 | Bağımsız inceleme düzeltmeleri: üstte pencere varken uzak görüntü klavyeyi almaz (`_covered`), `transferNetworkCheckProvider` (süren aktarımda ağ türü), okunamayan tercih kaydı (`loadAppPrefs` null), `ServiceError` önceliği, canlı İşlemler kutusu; sürüm 0.9.0 |
| 2026-12-22 | Faz 10 / Task 6–7 | Uygulamalar bölümü (`AppsPage`, `AppActions`, `apps_providers`, `pollWhileVisible`), sabitleme (`AppPrefs.pinnedApps`), telefon ve PC Genel bakış kutuları; a11y ve görsel testlerde yeni sayfa |
| 2026-12-22 | Faz 10 / inceleme | Eskimiş kimlikte kendi iletisi; tarama hatası görünür; simge istekleri satır sayar, geçici hatada yinelenir |
| 2026-12-22 | Faz 11 / Task 5 | Yerel pano: `LocalClipboard` ve `rc/clipboard` kanalı |
| 2026-12-22 | Faz 11 / Task 6 | `ClipboardBox`, `ClipboardActions`, uzak ekranda Pano menüsü, `AccessSettings`'te **Pano paylaşımı** |
| 2026-12-22 | Faz 11 / inceleme | Android hedefinde Pano kutusu ne yapılacağını yazar |
| 2026-12-22 | Faz 12 / Task 4 | `notification_mirror.dart`, `desktop_tray.dart`; `AppPrefs.mirrorDevices`/`hideNotificationContent`; `AgentSession` bildirim metotları |
| 2026-12-22 | Faz 12 / Task 6 | `NotificationsPage`, `DeviceSection.notifications` (yalnız PC), bildirim ayarları |
| 2026-12-22 | Faz 12 / Task 5 | Pencere saat yanına inince ekran yayını durur (`DesktopTray.hidden`); yansıtma üstte tam sayfa varken de sürer |
| 2026-12-22 | Faz 12 / inceleme | Yeniden eşleştirmede bağlanır, `available` gelince hep yeniden abone olur, kopukken güncellenen sohbet uyarır, kapanınca bekleyen uyarı silinir |
| 2026-12-22 | Faz 13 / Task 4–7 | `gamepad/` (düzen, giriş, oturum, ekran, düzenleyici), `GamepadPage`, `DeviceSection.gamepad`, `AppPrefs.padLayouts`/`padLayoutId`/`padVibration`; `AgentSession` kol metotları |
| 2026-12-22 | Faz 13 / inceleme | Basılı düğme yeniden bağlanınca gider, boyut değişince bırakılır; uçuşta düz duruş bağlanınca alınır; WebRTC eşi `dispose` edilir |
| 2026-12-22 | Faz 14 / Task 2 | `bluetooth_input/`: HID tanımı ve raporları, Türkçe Q ve İngilizce düzenler, gönderim sırası, dokunmatik yüzey, kanal arayüzü |
| 2026-12-22 | Faz 14 / Task 4 | `BluetoothInputPage`, `btInputProvider`, `btPadProvider`, `PadLink`, `PadLayoutPicker`; özel tuş çubuğunun dokunma alanı 44'e çıktı |
| 2026-12-22 | Faz 14 / inceleme | Kol kapanırken hareket durur ve en son boş rapor gider; durma nedeni ve düğmesi Bluetooth durumuna uyar; Ctrl + simge doğru kısayol gönderir |
| 2026-12-22 | Pano eşitleme ve kol kurulumu | `ClipboardSync`, `ClipboardBox` anahtarı, `backgroundDevicesProvider`, `PadDriverSettings`; Gönder/Al ve ekran üst çubuğundaki Pano menüsü kalktı; sürüm 1.4.1 |
| 2026-12-22 | Bilgisayara gönder | `screens/send_text_sheet.dart`: metni seçilen PC'nin panosuna yazar; eşleşme deposunu yalnız okur (ana uygulamayla aynı anda çalışabilir) |
| 2026-12-23 | 1.4.1 | `test/golden/tolerant_comparator.dart`: Windows'un farklı harf kenarı yumuşatması elenir; kayma ve renk değişimi yakalanır. Referans resimler yalnız Linux'ta üretilir |
| 2026-12-23 | 1.4.2 | `AppsSection`: Uygulamalar / İşlemler geçişi (`AppsView`, `NavNotifier.setAppsView`); `DeviceSection.processes` kalktı. Görsel referanslar Windows'ta da üretilebilir |
| 2026-12-23 | 1.4.3 | `FileViewer` (fotoğraf, video, varsayılan uygulama), `ViewCache` (1 gün), `openKindOf`, `localFileOpenerProvider` (ADR-0045) |
| 2026-12-23 | 1.5.0 | `ShortcutsPage`, `ShortcutsBox`, `Shortcut`/`ShortcutPage`, `DeviceSection.shortcuts`, `AppPrefs.shortcuts` (ADR-0046) |
| 2026-12-23 | 1.5.1 | `KeyShortcut`, `comboKeys`, tuş birleşimi seçme penceresi |
| 2026-12-23 | 1.5.2 | Kısayol sayfaları, sürükleyerek sıralama, tuş birleşimi simgeleri (`shortcutIcons`) |
| 2026-12-23 | 1.6.0 | Bilgisayarın sesi kutusu (`PcAudioBox`, `state/pc_audio.dart`), **Sesi sormadan dinleme** ayarı |
| 2026-12-23 | 1.6.2 | Bilgisayarın sesinde gecikme ve kalite seçimi (`PcAudioDelay`) |
| 2026-12-23 | 1.7.0 | Sunum bölümü (`PresentationPage`, `state/presentation.dart`): slayt geçişi, süre sayacı |
| 2026-12-23 | 1.7.1 | Sunumda işaretçi alanı (`PointerPad`) |
| 2026-12-23 | 1.8.0 | **Fotoğraf yedeği** bölümü (`photo_backup_page.dart`), klasör seçici (`folder_picker.dart`) |
| 2026-12-23 | 1.8.1 | Otomatik yedek ayarı (`AutoBackupBox`), `autoBackupSyncProvider` |
| 2026-12-23 | 1.8.2 | Yedekte videolar, sürdürme ve `BackupHistoryPage` |
| 2026-12-23 | 1.9.0 | Cihaz ayarlarında **Telefona gelen uyarılar** (`pc_alert_settings.dart`) |
| 2026-12-23 | 1.9.1 | İşlemler listesinde **Bitince haber ver** zili |
| 2026-12-23 | 1.10.0 | Bildirimler sayfasında yanıt kutusu |
| 2026-12-23 | 1.11.0 | `SendFilesSheet` |
| 2026-12-23 | 1.12.0 | Pano kutusunda görsel anahtarı |
| 2026-12-23 | 1.13.0 | **Telefonumu bul** kutusu |
| 2026-12-23 | 1.14.0 | Ayarlar'da **Otomasyonlar** |
| 2026-12-23 | 1.14.1 | Kural ekranında saat, gün ve pil düzeyi |
| 2026-12-23 | 1.14.2 | **Kural geçmişi**, **Otomasyon çalışınca** uyarısı |
| 2026-12-23 | 1.14.3 | **Bilgisayar telefonu klavye olarak tanımıyor** iletisi, yeni eşleme adımları; sayfa açıkken ekran açık kalır |
| 2026-12-23 | 1.15.0 | **Fare ve klavye** bölümü (`RemoteInput`: Wi-Fi ve Bluetooth), listede ulaşılma durumu (`reachable.dart`), ayrı Bluetooth girişi kalktı |
| 2026-12-23 | 1.15.1 | Önce ağ, yoksa Bluetooth (`state/bluetooth_link.dart`, `AgentSessionNotifier`); Bluetooth'tan ilk eşleşme |
| 2026-12-23 | 1.15.2 | Elle bağlantı seçimi (`widgets/link_picker.dart`, `AgentSessionNotifier.choose`), bilgisayardan telefona Bluetooth yolu, görüntüsüz yayına açıklama (`noVideo`) |
| 2026-12-23 | 2.0.0 | Dosya arama (`screens/file_search_page.dart`); klasör indirme (`state/folder_download.dart`: `listFolder`, `FolderJob`; `TransfersNotifier.downloadFolder` dosyaları sırayla tek satırda indirir, `FolderJob.next`'ten sürer); `DownloadSink.createFolder` / `finishInFolder` |
| 2026-12-23 | 2.1.0 | Ana ekran kısayolları: `state/home_shortcuts.dart` (bilgisayar seçimi, eşitleme, kısayoldan açılan sayfa), `settings/home_shortcut_settings.dart` |
| 2026-12-23 | 2.2.0 | Çalan medya kartı (`NowPlayingCard`, `state/now_playing.dart`): Ses bölümünde ve Genel bakışta |
| 2026-12-23 | 2.3.0 | Gelen arama: `incoming_calls.dart`, `IncomingCallBar`, `AppPrefs.callDevices`/`callsOff`, `DesktopTray.clear` |
| 2026-12-23 | 2.4 | Kamera sayfası, `cameraSessionProvider`, **Bütün uygulamalarda kullan** |
| 2026-12-24 | 2.5.0 | Tam ekranda geri (`ScreenViewScreen`), gizlenebilen kısayol tuşları (`AppPrefs.showKeysBar`) |
| 2026-12-24 | 2.6.0 | Adres sayfası (`settings/address_settings.dart`, `NavState.settingsAddresses`); `TooManyAddressesException` kalktı |
| 2026-12-24 | 5.6.1 | `screens/balance/parent_password.dart`; ortak hesap anahtarı; sınır konamayan satırda açıklama; Yönetici Modu penceresinde ebeveyn parolası |
| 2026-12-24 | 5.6.2 | "Şimdi çocuk kullanıyor": hesap satırları, tepsi menüsü (`NotificationMirror`, `PcShell`) |
| 2026-12-24 | 5.6.3 | `balance/day_limits.dart` (günlere göre süre), `balance/holidays.dart`; okul gecesi düzeni |
| 2026-12-24 | 5.6.4 | `balance/kids.dart`: profil, çocuk seçimi, `KidPreset` |
| 2026-12-24 | 5.6.5 | `balance/child_page.dart` (`ChildPage`): kalan süre, kurallar, Ne görülüyor? |
| 2026-12-24 | 5.6.6 | `balance/protection.dart` (`ProtectionPage`) |
| 2026-12-24 | 5.6.7 | `balance/quick.dart`, `state/quick_approver.dart` |
| 2026-12-24 | 5.6.8 | `balance/app_rules.dart` (`AppRulesPage`), `balance/app_picker.dart` |
| 2026-12-24 | 5.6.9 | `balance/app_rules.dart` üç durum |
| 2026-12-24 | 5.6.10 | `balance/categories.dart` (`CategoriesPage`) |
| 2026-12-24 | 5.6.11 | `balance_page.dart` ödev saati satırı |
| 2026-12-24 | 5.6.12 | `balance/week_page.dart` (`WeekPage`) |
| 2026-12-24 | 5.6.13 | `balance/breaks.dart` |
| 2026-12-24 | 5.6.14 | `balance/tasks.dart` |
| 2026-12-24 | 5.6.15 | `balance/all_computers.dart`: bütün bilgisayarların özeti |
| 2026-12-24 | 5.7.2 | `screens/network_guard.dart`: Güvenlik ağı sayfası; `netguard_ui` paketine bağlantı, parmak izi ve bildirim (ADR-0086) |
| 2026-12-24 | 5.7.3 | `state/guard_store.dart`: bekleyen değişikliklerin şifreli deposu; `network_guard.dart` ortak kurallar ve telefonun başındaki sayfa (ADR-0087) |
| 2026-12-24 | 5.7.4 | `state/guard_installer.dart`: motoru kuran taraf; ayarlardaki satır kurulu değilken de görünür (ADR-0088) |
| 2026-12-24 | 5.7.6 | Tek dosya indirmede ad `safeLocalName`'den geçer |
| 2026-12-24 | 5.8.0 | `screens/guard_hub.dart`: bütün cihazların Güvenlik ağı durumu; `GuardRemover` ile kaldırma (ADR-0089) |
| 2026-12-24 | 5.10.0 | `incoming_call_bar.dart`: **Yanıtla** ve **Reddet** (ADR-0091) |
| 2026-12-24 | 5.11.0 | `AppPrefs.btBackground`, `BtInputDevice.setBackground` (ADR-0092) |
| 2026-12-24 | 5.12.0 | `rc_en.arb`, `AppPrefs.language`, `l10nProvider`, `languageSyncProvider`, `rootLabel`: İngilizce arayüz (ADR-0093) |
| 2026-12-25 | 6.0.0 | `state/app_update.dart`, `widgets/update_card.dart`: yeni sürüm kartı ve Hakkında satırları; `AppPrefs.updateCheck` (ADR-0094) |
| 2026-12-25 | 6.1.0 | **Klasör eşitleme** bölümü: `state/folder_sync.dart`, `screens/device/folder_sync_page.dart` (ADR-0095) |
| 2026-12-25 | 6.2.0 | Ekran kaydı (ADR-0096): `screen/h264_mp4` (MP4 yazıcı), `screen/screen_recorder`, `screen/recording_badge`; ekran çubuğunda kaydet düğmesi |
| 2026-12-25 | 6.3.0 | Misafir (ADR-0097): `GuestView`, `GuestLeft`, `startGuestPairing`; `ownAgents` kendi başına bağlanan işlerden misafir olunan cihazları çıkarır |
| 2026-12-25 | 6.4.0 | Sesli komut (ADR-0098): `lib/src/voice/` — `voice_command.dart` cümle çözümleyicisi, `voice_runner.dart` cihazda uygulama, `voice_sheet.dart` pencere ve düğme, `speech_input.dart` kanal |
| 2026-12-28 | 6.5.0 | Dijital denge ekranları `digital_balance_ui` paketinden (ADR-0099); `state/balance.dart` `RcBalanceHost`, `screens/balance_page.dart` parola sayfaları ve giriş |
| 2026-12-28 | 6.5.1 | `BalanceDevicesRow` (Cihazlar satırı); `BalanceView` motor kurulu değilken eşli cihazda nasıl kurulacağını yazar |
| 2026-12-28 | 6.5.2 | `widgets/managed_device_bar.dart`: Dijital denge'nin üstündeki cihaz seçimi; bölüm kendi kayar (`SectionBody` yok), altyazısı çubuktadır; `RcBalanceHost.name` |
| 2026-12-28 | 6.5.3 | `ManagedDeviceBar.section`: çubuk Güvenlik ağında da; `NetworkGuardSection` kendi kayar, `NetworkGuardPending` bağlantı yokken bekleyenleri gösterir; `guardGlanceText` |
| 2026-12-29 | 6.5.4 | digital-balance 1.1.1 ekranları: süre, saat ve tarih silindirle seçilir. `pickClock` artık o paketten gelir, otomasyon saati de onu kullanır |
| 2026-12-30 | 6.6.0 | `shell/phone_bar.dart` (alt menü, orta tuş), `RcTab` ve `NavNotifier.openTab`; `RcPage.thisDevice` kalktı, `SettingsSection.thisDevice` geldi, `ThisDeviceScreen` Ayarlar'ın içeriği. `screens/files_switch.dart` (Dosyalar ve Aktarımlar), `screens/section_pick.dart` (cihaz seçimi ve desteklemeyen cihaz). Menü düğmesini telefonda da `ShellScope` verir |
| 2026-12-30 | 6.6.1 | `widgets/device_chips.dart` (`DeviceChips`: eşli cihazlar yan yana), menü ve Genel bakış'ın üstünde; `NavNotifier.openDevice(keepMenu:)` menüyü açık bırakır. `PhoneOverview` dört kutu gösterir, gerisi menüdedir |
| 2026-12-30 | 6.6.2 | Onay penceresi (`elevation_dialog.dart`) `ElevationStatus.notice` ile kimin sınırı olduğunu yazar ve yönetici adını dolu getirir; `withLocalElevation(title:)` onaylanacak işi yazar. Eşleştirme kartında "Kod … geçerli" |
| 2026-12-30 | 6.6.3 | Dijital denge ekranları 1.2.0: kısa kişi sayfası, `LendSetting`/`LendCard`. Üstteki cihazlar `BalanceDevices` (`balance_page.dart`), `DeviceChips`'i `agents`, `onHere` ve `allLabel` ile kullanır |
| 2026-12-30 | 6.6.4 | Geçişler tek dosyada: `widgets/motion.dart` (`RcPageTransitions` temada, `showRcDialog`, kabukta `PageMotion`; yönü `NavState.depth` verir). `watchLast` (`state/last_value.dart`) son okunan değeri tutar, `DeviceChips` ilk yerleşimde seçili cihaza kayar. Dijital denge ekranları 1.2.1 |
| 2026-12-30 | 6.6.5 | Uygulama simgesi `branding/app-icon.svg`'den, 24 px ve altı `app-icon-small.svg`'den `branding/build_icons.py` ile üretilir; Android'in yuvarlak ve tek renkli simgesi `ic_launcher_foreground.xml` ve `ic_launcher_monochrome.xml` |
| 2026-12-30 | 6.6.6 | Dosyalar'daki video tam ekran olur (`file_viewer.dart`): oynatıcı aynı kalır, yalnız yerleşim değişir. Telefonda `LandscapeScope(portrait:)`, bilgisayarda `DesktopShell.setFullscreen` |
| 2026-12-30 | 6.6.7 | Arayüz yazıları kısaldı (`rc_tr.arb`, `rc_en.arb`); yazım kuralı `docs/development-guidelines.md` içinde. Dijital denge ekranları 1.2.2 |
| 2026-12-30 | 7.0.0 | Dijital denge ekranları 1.3.0: Denetlediklerim. Köprüde `balance.adopt` (`windows-agent/internal/server/balance.go`), kurulan motor 1.3.0. Denetim kaydında ve telefon düğmesinde kişiye özel sözler genelleşti |
| 2026-12-30 | 7.1.0 | Dijital denge ekranları 1.4.0: kişi seçerek verme. `DesktopTray.setStatus` kişileri de alır, `giveRequests` |
| 2026-12-30 | 7.2.0 | `FileViewer` videoyu inerken oynatır, `MediaControls.parts` inen yerleri gösterir. `TransferGateway.range`, `ViewCache.sparse` |
| 2026-12-31 | 7.2.1 | `FileViewer` büyük fotoğrafın önce küçük halini gösterir |
| 2026-12-31 | 7.3.0 | `QuickKeys` (`AppPrefs.quickKeys`), `QuickKeysPage`: ana sayfada 2, 4 ya da 6 tuş, sırası değişir |
| 2026-12-31 | 7.4.0 | `LockPage`, `LockHost` (bilgisayardaki onay penceresi), `deviceLockProvider` |
| 2026-12-31 | 7.4.1 | `LockPage`: verilen hesap ve yönetici uyarısı |
| 2026-12-31 | 7.4.2 | `LockedDialog` (kilitli ayara dokununca), `LockPage` izin, kod ve yönetenler |
| 2026-12-31 | 7.4.3 | `withPhoneLock`: kilitli ayarda izin penceresi, izin gelince işlem sürer. `LockPage` ve `LockHost` telefon metinleri |
| 2026-12-31 | 7.4.4 | `lockedFunctionsProvider` yetenekleri kapatır. `FunctionGate`, `LockedNotice`: kilitli bölümün yerindeki sayfa. `LockPage`'de işlev seçimi |
| 2026-12-31 | 7.4.5 | `AppLock` (`RcApp`'te bütün sayfaların üstünde) ve `LockScreen`. Süren görüşme kilit ekranında görünür |
| 2026-12-31 | 7.5.0 | `PhoneTimeClient`, `phoneTimeProvider`; `BalanceView` telefon seçiliyken `PhoneLimitView` gösterir. Denge cihaz listelerinde telefonlar da vardır |
| 2026-12-31 | 7.5.1 | `RcBalanceHost.peers`: süresi birleşebilecek bilgisayarlar. Ekran digital-balance 1.6.0'da (`SharedTimeGroup`). Birlikte çalışma testi iki ajan ve iki motor başlatır |
| 2026-12-31 | 7.5.2 | Uygulama seçiminde site adresi yazılabilir (`BalanceList.sites`, digital-balance 1.7.0). Ajan değişmedi: `site:<ad>` kimliği köprüden olduğu gibi geçer |
| 2026-12-31 | 7.6.0 | `PhoneApproval`, `ApprovalPage` (Ayarlar > Uygulama); `openElevation` önce parmak izini dener |
| 2026-12-31 | 7.6.1 | `ScreenViewScreen._approve`: yayında yetkiyi parmak iziyle açar. `ApprovalHooks` (`balance_link.dart`) ve Güvenlik ağının `_Link`'i kabul edilen parolayla telefonu tanıtır, sayfalardaki eski anahtar ayarı da açar |
| 2026-12-31 | 7.7.0 | Kullanım saatlerinin yeni sayfası digital-balance'tadır (`WeekHoursPage`, 1.8.0 dalı). Ajan ve motor değişmedi, `balance.hours` aynı biçimde gider |
| 2027-01-01 | 7.7.1 | **Kapalı** gün ve 60 aralık digital-balance 1.8.0'dadır (`BalanceList.hoursMax`, `BalanceRule.closed`). Bilgisayardaki motor eskiyse seçenek görünmez. `protocol/digitalbalance` 1.8.0 sözleşmesidir |
| 2027-01-01 | 7.7.2 | `PhoneTimeClient.set` kuralı olduğu gibi yollar (`PhoneLimit.toJson`). Ödev saati ve telefon `WeekHoursPage`'i kullanır, eski pencere kalktı |
| 2027-01-01 | 7.8.0 | `screen/screen_zoom.dart`: büyütme hesabı (`rect`, `frame`, `cursor`). `screen_zoom_view.dart`: düğmeler, küçük harita, alan çerçevesi. `TouchToPcMapper.onPinch` iki parmağın yakınlaştırma mı kaydırma mı olduğuna kare tamamlanınca karar verir, dokunulan noktayı dokunulduğu anda çevirir |
| 2027-01-01 | 7.8.1 | `ScreenSessionNotifier.pcCursor` ve `watchCursor`: bilgisayarın imleci yalnız görüntü onu izlerken istenir. Telefonun kendi hareketinden sonra yarım saniye dönen yer yok sayılır |
| 2027-01-01 | 7.9.0 | `directCallProvider`: görüşme sayfasının düğmesi ve yazısı. Kararı bilgisayar verir |
| 2027-01-01 | 7.9.1 | `SupportCall.addingIn`: sorulmadan eklenen ortamın geri sayımı. Süreyi `support.add` yanıtı verir |
| 2027-01-01 | 7.10.0 | `digital_balance_ui` 1.9.0: `BalanceList.shutdownLock`. Günlükte `balance.shutdownLock` ve `balance.power` |
| 2027-01-01 | 7.10.1 | `digital_balance_ui` 1.9.0: **Koruma** sayfasında kapatma bölümü |
| 2027-01-01 | 8.0.0 | `lib/src/guide/`: ilk açılış rehberi (`FirstOpen`, `GuidePage`, `guideRequestProvider`) ve boş Cihazlar kartı. `lib/src/help/scene.dart`: çizilmiş adım resimleri (ADR-0118) |
| 2027-01-01 | 8.1.0 | Yardım (`lib/src/help/`): `HelpPage` (arama, başlıklar, anlatım), `topic.dart` (konu modeli), `library.dart` (liste ve arama), `topics/` (başlık başına bir dosya: Kurulum, Cihazlar ve bağlantı, Sorun çözme). `openHelp(topic:)` bir anlatımı doğrudan açar. |
| 2027-01-01 | 8.1.1 | Yardım konuları: `topics/screen.dart` (yakınlaştırma dahil), `topics/input.dart`, `topics/files.dart`. Ortak adımlar ve resimler `topics/common.dart`'ta. |
| 2027-01-01 | 8.1.2 | Yardım konuları: `topics/apps.dart`, `sound.dart`, `phone.dart`, `chat.dart` (sormadan görüşme dahil). Geniş düzende arama kutusu sabit durur, açılan başlık listede görünür yere kayar. |
| 2027-01-01 | 8.1.3 | Yardım konuları: `topics/balance.dart` (kapatmadan önce şifre dahil), `guard.dart`. Kalın adlar testte iki paketin metinleriyle de karşılaştırılır. |
| 2027-01-01 | 8.1.4 | Yardım konuları: `topics/security.dart`. Planlanan bütün başlıklar tamam. |
| 2027-01-02 | 8.2.0 | `lib/src/help/help_here.dart`: sayfa ve hata → anlatım eşlemesi (`helpForSection`, `helpForSettings`, `helpForError`), `HelpTitle`, `HelpLinkButton`, `helpSnackBar`. `PageFrame.help` başlığa soru işareti koyar. `report.dart`: sorun bildirme adresi (`kReportAddress`, boş) ve satırı. |
