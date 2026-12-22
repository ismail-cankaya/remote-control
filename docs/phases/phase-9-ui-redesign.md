# Faz 9 — Arayüz Yenileme

| | |
|---|---|
| **Branch** | `phase-9-ui-redesign`; bulut oturumunda `claude/jolly-euler-nn6luj` (güncel `main` `b94cf5b`'den) |
| **Durum** | 👀 Gözden geçirmede — Task 0–14 kodu ve bağımsız inceleme bitti; Windows derlemesi ve demo (Task 15) [açık](#açık-işler) |
| **Projeler** | `packages/rc_ui`, `packages/rc_core`, `desktop-app`, `mobile-app`, `windows-agent`, `protocol` |

## Amaç
Telefon ve PC uygulamasını kutulu, menülü, temalı ve yeni özelliklere açık bir arayüze geçirmek.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Uygulama Cihazlar ile açılıyor; cihaz seçilince özellikler kutularda görünüyor ve kutudan açılıyor.
- [ ] Telefonda menü tam ekran açılıyor; menü düğmesi, sola kaydırma ve geri tuşuyla kapanıyor.
- [ ] PC'de yan menü düğmeyle ve `Ctrl+B` ile tamamen kapanıyor, durumu hatırlanıyor.
- [ ] Beş tema ve üç mod çalışıyor; seçim uygulama yeniden açılınca korunuyor; karanlık Klasik siyah.
- [ ] Ayarlar'ın yedi bölümü taslaktaki satırlarla çalışıyor; aynı ayar iki yerde yok.
- [ ] Faz 1–8 özellikleri (eşleştirme, panel, dosya, ekran, klavye yakalama, yeniden bağlanma) eskisi gibi çalışıyor.
- [ ] Yapılmamış hiçbir özellik arayüzde görünmüyor.

## Faz Başında Karara Bağlananlar
| Konu | Kaynak | Durum |
|---|---|---|
| Kutular + yan menü, Ayarlar'ın yedi bölümü, beş tema (varsayılan Klasik), Faz 9 | [Tasarım belgesi](../design/2026-12-22-ui-redesign-plan.md) | ✅ Kabul (kullanıcı, 2026-12-22) |
| Gezinme, oturum ömrü, tercihlerin yeri, ajan eki, günlük dışa aktarma | [ADR-0036](../adr/0036-ui-navigation-and-theming.md) | ✅ Kabul (kullanıcı, 2026-12-22) |

# Faz 9 Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Sekmeli arayüzün yerine, tek bölüm listesinden üretilen kutulu ve menülü telefon ve PC kabuklarını koymak; bütün ayarları tek sayfada toplamak.

**Architecture:**
- **Durum (`rc_ui`):** `NavState` açık sayfayı, cihazı ve bölümü; `AppPrefs` kumanda tercihlerini tutar.
- **Kabuklar (`rc_ui`):** `PhoneShell` ve `PcShell` aynı sayfaları farklı yerleşimle çizer. Uygulamalar yalnız kendi parçalarını verir (QR tarayıcı, telefon izinleri, yönetim kanalı).
- **İçerik:** `FilesTab`, `ProcessesTab`, `ScreenTab`, `PowerSection`, `AudioSection` davranışı korunur; yeni sayfalara yerleştirilir ve yeniden renklendirilir.

**Tech Stack:** Flutter, `material_ui`, Riverpod, mevcut paketler. Yeni paket yok; Manrope yazı tipi dosyaları (OFL) eklenir. Go tarafında standart kitaplık.

**Spec:** [Tasarım belgesi](../design/2026-12-22-ui-redesign-plan.md) ve taslak görselleri, [ADR-0036](../adr/0036-ui-navigation-and-theming.md).

## Global Constraints
- Bu plan, kullanıcı ADR-0036'yı onaylamadan ve Faz 8 birleştirilmeden uygulanmaz.
- Commit mesajına yapay zekâ imzası eklenmez; push ve merge yalnız kullanıcının açık onayıyla.
- Her görevin commit'i şunları da içerir: bu dosyadaki kutucuk ve değişen projenin `docs/code-overview.md` açıklaması.
- Arayüz metinleri Türkçe, `packages/rc_ui/lib/l10n/rc_tr.arb` içinde; sonra `flutter gen-l10n` (çıktı commit edilir). Uygulamaya özgü metinler bugünkü yerinde kalır.
- Renk değerleri yalnız [`palettes.json`](../design/ui-redesign/palettes.json) içinden; ekran kodunda sabit renk yok (uzaktan görüntünün siyah zemini hariç).
- Kutu köşesi 20, düğme köşesi 12. Dokunma alanı en az 44 px; PC'deki sık listelerde 32 px.
- Durum yalnız renkle anlatılmaz. Metin karşıtlığı en az 4,5:1.
- Yapılmamış özellik için kutu, satır veya "yakında" yazısı eklenmez.
- `flutter test` ve `flutter analyze` şu dört klasörde çalıştırılır: `packages/rc_core`, `packages/rc_ui`, `desktop-app`, `mobile-app`. Aşağıda "tam Dart doğrulaması" bunu anlatır.

## Review Focus
1. **İlk bağlantıda adres ve platform aynı anda kaydedilir:** ikisi de kalmalı, biri diğerini ezmemeli (Task 3).
2. **Aktarım sürerken Wi-Fi'den mobil veriye geçilir:** aktarım kendiliğinden sürüp kotayı harcamamalı (Task 9).
3. **Tercih kaydı bozuk veya depo yanıt vermiyor:** uygulama varsayılanlarla açılmalı (Task 2).
4. **Açık cihaz başka yerden kaldırılır veya "Son cihaz" artık kayıtlı değildir:** Cihazlar açılmalı, boş sayfa kalmamalı (Task 4).
5. **Kumanda başka sayfadayken veya uzaktan görünüm açıkken eşleştirme isteği gelir:** onay sorusu yine görünmeli (Task 5).

## Dosya Yapısı (`packages/rc_ui/lib/src/`)
| Yer | Sorumluluk |
|---|---|
| `theme/rc_palettes.dart`, `theme/rc_colors.dart`, `theme.dart` | Paletler, `ThemeExtension`, `ThemeData` |
| `state/app_prefs.dart` | Kumanda tercihleri ve deposu |
| `nav/nav_state.dart`, `nav/device_sections.dart` | Gezinme durumu, tek bölüm listesi |
| `widgets/` | `RcBox`, `StatusDot`, `SettingsGroup` ve ayar satırları |
| `shell/phone_shell.dart`, `shell/pc_shell.dart`, `shell/pairing_host.dart` | Kabuklar ve eşleştirme onayı |
| `screens/device/` | Cihaz sayfası, telefon ve PC Genel bakışı |
| `screens/settings/` | Ayarlar sayfası, bölüm başına bir dosya |

---

### Task 0: Hazırlık
- [x] **Step 1:** Kullanıcının ADR-0036 ve plan onayı kaydedilir: ADR durumu ve `docs/adr/README.md` satırı "Kabul".
- [x] **Step 2:** Faz 8'in `main`'e birleştirildiği doğrulanır (`git merge-base --is-ancestor phase-8-pc-to-pc main` → çıkış 0), `phase-9-ui-redesign` güncel `main`'den açılır, `docs/README.md` güncellenir.
- [x] **Step 3:** Tam Dart doğrulaması ve `windows-agent`'ta `go test ./...` → PASS (başlangıç durumu). Commit `docs(phase-9): faz başladı`

### Task 1: Temalar ve yazı tipi
**Files:** Create `theme/rc_palettes.dart`, `theme/rc_colors.dart`, `packages/rc_ui/fonts/` (Manrope 400, 500, 600, 700, 800 ve `OFL.txt`); Modify `theme.dart`, `rc_ui.dart`, `packages/rc_ui/pubspec.yaml`, uygulamaların `app.dart`'ı; Test `packages/rc_ui/test/theme_test.dart`

**Interfaces — Produces:**
- `enum RcThemeId { classic, graphite, night, forest, amber }`
- `class RcColors extends ThemeExtension<RcColors>`: `palettes.json`'daki 18 anahtarla aynı adlı `Color` alanları; `static RcColors of(BuildContext)`
- `RcColors rcPalette(RcThemeId id, Brightness b)`
- `ThemeData buildRcTheme(Brightness b, [RcThemeId id = RcThemeId.classic])`

- [x] **Step 1:** Kırmızı testler:
  - `rcPalette` her tema ve mod için `docs/design/ui-redesign/palettes.json` ile birebir aynı (test dosyayı okur)
  - `rcPalette(classic, dark).ground == Color(0xFF000000)`
  - on paletin hepsinde şu çiftler ≥ 4,5:1: `ink`/`ground`, `ink`/`surface`, `ink`/`raised`, `muted`/`ground`, `muted`/`surface`, `onAccent`/`accent`, `onSelected`/`selected`, `danger`/`surface`, `danger`/`dangerSurface`, `onHero`/`hero`, `heroMuted`/`hero`, `onHeroButton`/`heroButton`
  - `buildRcTheme(dark).scaffoldBackgroundColor` = `ground`, `colorScheme.primary` = `accent`, `colorScheme.error` = `danger`, yazı ailesi `packages/rc_ui/Manrope`
- [x] **Step 2:** `flutter test test/theme_test.dart` → FAIL
- [x] **Step 3:** Uygulama. Yazı tipi resmî Manrope deposundan bir kez indirilir; lisans `LicenseRegistry`'ye eklenir. Bir palet çifti testten geçmezse renk kodda değiştirilmez, kullanıcıya bildirilir.
- [x] **Step 4:** Tam Dart doğrulaması → PASS. Commit `feat(rc_ui): beş tema ve Manrope yazı tipi`

### Task 2: Kumanda tercihleri
**Files:** Create `state/app_prefs.dart`; Modify `rc_ui.dart`, uygulamaların `main.dart` ve `app.dart`'ı, `test/fakes.dart`; Test `test/app_prefs_test.dart`, uygulamaların `app_test.dart`'ı

**Interfaces — Produces:**
- `class AppPrefs` (değişmez, `copyWith`, `toJson`, `factory AppPrefs.fromJson(Object?)`):

| Alan | Tür | Varsayılan |
|---|---|---|
| `mode` | `ThemeMode` | `system` |
| `theme` | `RcThemeId` | `classic` |
| `startPage` | `StartPage { devices, lastDevice }` | `devices` |
| `lastDeviceId` | `String?` | null |
| `fileSort` | `FileSort` | `name` |
| `downloadDir` | `String?` | null (İndirilenler) |
| `autoReconnect`, `discovery`, `askOnMobileData` | `bool` | `true` |
| `quality` | `ScreenQuality` | `medium` |
| `deviceQuality` | `Map<String, ScreenQuality>` | boş |
| `startFullscreen` | `bool` | `false` |
| `showStats` | `bool` | `true` (bugünkü davranış) |
| `touchMode` | `TouchMode` | `direct` |
| `sideMenuOpen` | `bool` | `true` |

- `abstract class AppPrefsStore { Future<String?> read(); Future<void> write(String json); }` ve `SecureAppPrefsStore` (anahtar `rc.appPrefs.v1`)
- `Future<AppPrefs> loadAppPrefs(AppPrefsStore store, {Duration timeout = const Duration(seconds: 2)})`
- `initialAppPrefsProvider` (`Provider<AppPrefs>`; `main` override eder, varsayılan `AppPrefs()`), `appPrefsStoreProvider`
- `appPrefsProvider`: `NotifierProvider<AppPrefsNotifier, AppPrefs>`; `Future<void> change(AppPrefs Function(AppPrefs) f)`

- [x] **Step 1:** Kırmızı testler:
  - her alan `toJson` → `fromJson` sonrası aynı; bilinmeyen anahtar yok sayılır; tek alan bozuksa yalnız o alan varsayılana döner
  - `loadAppPrefs`: kayıt yok, `"{bozuk"`, `read` hata atıyor, `read` hiç bitmiyor (sahte saat, 2 sn) → `AppPrefs()`
  - `change` durumu hemen değiştirir; `write` hata atarsa durum eski değere döner ve hata çağırana ulaşır
  - art arda iki `change` sırayla yazılır; son yazılan JSON iki değişikliği de içerir
  - iki uygulamada: tercih `mode: dark, theme: forest` iken `MaterialApp.themeMode == ThemeMode.dark` ve zemin Orman karanlık
- [x] **Step 2:** FAIL → uygulama. `main`: `WidgetsFlutterBinding.ensureInitialized()`, `loadAppPrefs`, sonra `runApp`; böylece ilk karede yanlış tema görünmez.
- [x] **Step 3:** Tam Dart doğrulaması → PASS. Commit `feat(rc_ui): kumanda tercihleri ve tema seçiminin saklanması`

### Task 3: Cihaz kaydı ve ağ durumu
**Files:** Modify `packages/rc_core/lib/src/client/paired_agent.dart`, `packages/rc_ui/lib/src/state/{providers,panel_providers}.dart`; Test `packages/rc_core/test/client/paired_agent_test.dart` (yoksa oluşturulur), `packages/rc_ui/test/state_test.dart`

**Interfaces — Produces:**
- `PairedAgent`: `String? platform`, `String? osVersion`, `String? customName`; `String get displayName` (`customName` yoksa `name`)
- `PairedAgentsNotifier`: `setInfo(String id, {required String platform, required String osVersion})`, `rename(String id, String? name)`, `addAddress(String id, AgentAddress a)`, `removeAddress(String id, AgentAddress a)`; hepsi `Future<void>`
- `class TooManyAddressesException implements Exception`
- `enum Presence { connected, onNetwork, notSeen, unknown }`; `presenceProvider`: `Provider.family<Presence, String>`

- [x] **Step 1:** Kırmızı testler:
  - üç yeni alanı olmayan eski JSON okunur; alanlar `withPrimary` ve `mergeAddresses` sonrası korunur; yeniden eşleştirmede `customName` korunur
  - `promote` ve `setInfo` aynı anda çağrılır (yazması geciken sahte depo) → depoda hem yeni birincil adres hem platform var
  - `rename('  ')` → `customName` null; 64 karakterden uzun ad kırpılır
  - `addAddress`: var olan adres tekrar eklenmez; 5 adres varken → `TooManyAddressesException`; `removeAddress` son kalan adresi silmez
  - oturum açılınca `platform` ve `osVersion` bir kez kaydedilir; değer aynıysa depoya yazılmaz
  - `presenceProvider`: oturum varsa `connected`; mDNS'te varsa `onNetwork`; yoksa `notSeen`; `discovery: false` iken `unknown`
  - `discovery: false` iken `AgentDiscovery.watch()` çağrılmaz ve bulunanlar listesi boş
- [x] **Step 2:** FAIL → uygulama. Bütün kayıt değişiklikleri notifier içinde tek sıradan geçer (bekleyen `Future` zinciri). `presenceProvider` oturum başlatmaz: yalnız açık cihazın durumuna bakar (`ref.exists`).
- [x] **Step 3:** Tam Dart doğrulaması → PASS. Commit `feat(rc_core): cihaz türü, görünen ad ve ağ durumu`

### Task 4: Gezinme durumu ve bölüm listesi
**Files:** Create `nav/nav_state.dart`, `nav/device_sections.dart`; Test `test/nav_state_test.dart`, `test/device_sections_test.dart`

**Interfaces — Produces:**
- `enum RcPage { devices, transfers, thisDevice, settings }`
- `enum DeviceSection { overview, screen, files, processes, audio, power, keys }`
- `enum SettingsSection { look, app, connection, screen, devices, access, about }`
- `class NavState { RcPage page; String? deviceId; DeviceSection section; SettingsSection? settings; String? settingsDeviceId; bool menuOpen; }`
- `navProvider`: `NotifierProvider<NavNotifier, NavState>`; `openPage`, `openDevice(String id, {DeviceSection section})`, `openSection`, `closeDevice`, `openSettings(SettingsSection? s, {String? deviceId})`, `setMenu(bool)`, `bool back()` (geri gidecek yer yoksa false)
- `class SectionDef { DeviceSection id; IconData icon; String Function(RcLocalizations) label; List<String> caps; Set<String> platforms; }`, `const deviceSections`
- `class SectionState { SectionDef def; CapabilityState state; }`; `List<SectionState> visibleSections(Capabilities? caps, String? platform)`

| Bölüm | Ad | Yetenekler (herhangi biri) | Platform |
|---|---|---|---|
| `overview` | Genel bakış | yok | ikisi |
| `screen` | Ekran | `screen.view` | ikisi |
| `files` | Dosyalar | `fs.read` | ikisi |
| `processes` | İşlemler | `process.list` | windows |
| `keys` | Telefon tuşları | `android.globalAction`, `power.lock` | android |
| `audio` | Ses ve medya | `audio.volume`, `audio.media`, `audio.streams`, `audio.ringer` | ikisi |
| `power` | Güç | `power.*` (altısı) | windows |

- [x] **Step 1:** Kırmızı testler:
  - `back()` sırası: açık telefon menüsü kapanır → bölümden `overview` → Cihazlar listesi → false; Ayarlar'da cihaz ayarı → bölüm listesi → Cihazlar sayfası; Aktarımlar → Cihazlar sayfası (seçili cihaz korunur)
  - `openDevice('b')` bölümü `overview` yapar, menüyü kapatır ve `lastDeviceId = 'b'` yazar
  - açık cihaz `pairedAgentsProvider`'dan silinince `deviceId == null`
  - açılış: `startPage: lastDevice` ve kayıtlı cihaz → o cihaz; cihaz artık kayıtlı değilse → Cihazlar
  - `visibleSections`: `unsupported` listede yok; `noPermission` ve `noSession` listede ama açılamaz; birkaç yetenekten biri `available` ise açık; `caps == null` → yalnız `overview`
  - açık bölüm yetenek değişince listeden düşerse bölüm `overview` olur; bağlantı koptuğunda (caps geçici null) bölüm değişmez
- [x] **Step 2:** FAIL → uygulama → PASS. Commit `feat(rc_ui): gezinme durumu ve tek bölüm listesi`

### Task 5: Ortak parçalar, Aktarımlar sayfası, eşleştirme onayı
**Files:** Create `widgets/{rc_box,status_dot,settings_group}.dart`, `screens/transfers_page.dart`, `shell/pairing_host.dart`; Modify `screens/panel/transfers_sheet.dart` (liste gövdesi ortaklaşır), `screens/this_device/this_device_screen.dart`; Test `test/transfers_page_test.dart`, `test/pairing_host_test.dart`, `test/this_device_screen_test.dart`

**Interfaces — Produces:**
- `RcBox({IconData? icon, String? title, Widget? child, VoidCallback? onTap, String? disabledReason})`
- `StatusDot(Presence p)`: nokta ve yazı birlikte — "Bağlı", "Ağda", "Ağda görünmüyor", "Durum bilinmiyor"
- `SettingsGroup({String? title, required List<Widget> children})`; satırlar `ValueRow`, `NavRow`, `SwitchRow`, `ChoiceRow<T>`, `ActionRow`
- `Future<void> saveSetting(BuildContext context, Future<void> Function() save)`: hatada SnackBar "Ayar kaydedilemedi" ve nedeni
- `PairingHost({required Widget child})`, `pairingOfferProvider` (`NotifierProvider<PairingOfferNotifier, PairingOffer?>`; `start()`, `stop()`)
- `TransfersPage()`

- [x] **Step 1:** Kırmızı testler:
  - `RcBox.disabledReason` verilince neden yazılır, dokunma çalışmaz, anlam ağacında devre dışı görünür
  - `PairingHost` altında "Bu cihaz" hiç açılmadan `admin.pairing.sasPending` gelir → onay penceresi; "Onayla" → `decide true`
  - uzaktan görünüm (`Navigator` ile açılmış sayfa) üstteyken de pencere görünür
  - `admin.pairing.failed` pencereyi kapatır ve `pairingOfferProvider` null olur
  - Aktarımlar: iki cihazın aktarımı tek listede, satırda cihaz adı var; "Sürdür", "Üzerine yaz", "Kaldır" bugünkü gibi; boşken "Aktarım yok"
- [x] **Step 2:** FAIL → uygulama. Eşleştirme olaylarını dinleme `ThisDeviceScreen`'den `PairingHost`'a taşınır; metinler değişmez.
- [x] **Step 3:** Tam Dart doğrulaması → PASS. Commit `refactor(rc_ui): ortak kutular, Aktarımlar sayfası ve eşleştirme onayı`

### Task 6: Ayarlar iskeleti ve Görünüm
**Files:** Create `screens/settings/{settings_page,look_settings}.dart`; Test `test/settings_page_test.dart`

**Interfaces — Produces:**
- `SettingsPage({required bool wide, Map<SettingsSection, WidgetBuilder> extra = const {}})`: `extra` uygulamaya özgü bölüm içeriğidir; içeriği olmayan bölüm listede görünmez
- [x] **Step 1:** Kırmızı testler:
  - dar: bölüm listesi, dokununca bölüm sayfası, geri ile liste; geniş: bölümler solda, içerik sağda, ilk açılışta Görünüm seçili
  - "Karanlık" ve "Orman" seçilince tema hemen değişir ve tercih yazılır; seçili tema onay simgesiyle de belli olur
  - kaydetme hatasında seçim eski hâline döner ve "Ayar kaydedilemedi" görünür
- [x] **Step 2:** FAIL → uygulama → PASS. Commit `feat(rc_ui): Ayarlar sayfası ve Görünüm bölümü`

### Task 7: Cihaz sayfası ve telefon kabuğu
**Files:** Create `screens/device/{device_page,phone_overview}.dart`, `shell/{phone_shell,phone_menu}.dart`; Modify `mobile-app/lib/app.dart`, ARB; Test `test/{device_page_test,phone_shell_test}.dart`, `mobile-app/test/app_test.dart`

**Interfaces — Produces:**
- `DevicePage({required String deviceId, required Widget Function(BuildContext, Capabilities?) overview})`: bugünkü `DevicePanelScreen`'in bağlantı, yeniden bağlanma şeridi, ön plana dönüş ve hata davranışı; içerik `navProvider.section`'a göre
- `PhoneShell({QrScanner? qrScanner, required Widget thisDevice, required Widget settings})`

- [x] **Step 1:** Kırmızı testler:
  - alt menü: Cihazlar, Aktarımlar, Bu cihaz, Ayarlar; sayfa değişince cihaz oturumu kapanmaz; Cihazlar listesine dönünce veya başka cihaz seçilince `FakeAgentSession` kapanır
  - Windows hedefi: büyük Ekran kutusu ile Dosyalar, İşlemler, Ses ve medya, Güç; Android hedefi: İşlemler yerine Telefon tuşları, Güç yok
  - `noPermission` Dosyalar kutusu "Telefonda izin verilmemiş" nedeniyle pasif
  - menü düğmesi menüyü tam ekran açar; düğme aynı konumda kalır ve yeniden basınca kapatır
  - sürükleme: menü parmağı izler; genişliğin yarısından az bırakılınca açık kalır, fazlasında kapanır; hızlı sola kaydırma kapatır; sistem geri tuşu kapatır
  - menüde seçili cihazın bölümleri, diğer cihazlar, genel sayfalar; pasif bölüm nedeniyle görünür
  - parmak izi uyuşmazlığında "Yeniden bağlan" yok, "Cihazı kaldır" var (bugünkü kural)
- [x] **Step 2:** FAIL → uygulama. Geri tuşu `PopScope` ile `NavNotifier.back()`'e bağlanır.
- [x] **Step 3:** Eski `DevicePanelScreen` testleri `DevicePage`'e uyarlanır: sekmeye dokunma yerine `openSection`; davranış beklentileri silinmez. Mobil uygulama yeni kabuğa geçer; masaüstü bu adımda eskisini kullanır.
- [x] **Step 4:** Tam Dart doğrulaması → PASS. Commit `feat(mobile-app): kutulu cihaz sayfası ve tam ekran menü`

### Task 8: PC kabuğu, Genel bakış ve İşlemler tablosu
**Files:** Create `shell/pc_shell.dart`, `screens/device/pc_overview.dart`, `screens/device/process_table.dart`; Modify `desktop-app/lib/app.dart`, `screens/panel/processes_tab.dart`; Delete `screens/panel/{device_panel_screen,general_tab}.dart` (artık kullanılmıyorsa); Test `test/{pc_shell_test,pc_overview_test,panel_processes_test}.dart`, `desktop-app/test/app_test.dart`

**Interfaces — Produces:** `PcShell({required Widget thisDevice, required Widget settings})`; genişlik < 900 px → dar

- [x] **Step 1:** Kırmızı testler:
  - 1280 px: menüde Tüm cihazlar, cihazlar, seçili cihazın bölümleri; altta Aktarımlar (süren aktarım sayısıyla), Bu cihaz, Ayarlar
  - düğme ve `Ctrl+B` menüyü tamamen kapatır (genişlik 0), içerik genişler, düğme başlığın soluna geçer; `sideMenuOpen` yazılır ve sonraki açılışta uygulanır
  - 800 px: menü kapalı başlar, içeriğin üzerine açılır, seçimden sonra ve `Esc` ile kapanır; bu durum `sideMenuOpen`'ı değiştirmez
  - uzaktan görünüm açıkken `Ctrl+B` menüyü değiştirmez, karşıya gider
  - Genel bakış: ses kaydırma `setVolume`, güç düğmeleri bugünkü onaylarla, işlem sonlandırma onay penceresiyle; bekleyen kapatma bandı görünür
  - İşlemler tablosu: Ad, CPU, Bellek sütunları; başlığa tıklayınca sıralar; arama ve onay bugünkü gibi; satır yüksekliği 32
- [x] **Step 2:** FAIL → uygulama → tam Dart doğrulaması PASS. Commit `feat(desktop-app): yan menü, canlı Genel bakış ve İşlemler tablosu`

### Task 9: Cihazlar sayfası, Uygulama ve Bağlantı ayarları
**Files:** Create `screens/settings/{app_settings,connection_settings}.dart`, `state/network_info.dart`; Modify `screens/devices_screen.dart`, `state/{panel_providers,transfers}.dart`, `screens/panel/files_tab.dart`, `desktop-app/lib/{app,download_sink_windows}.dart`, `mobile-app/lib/app.dart`, `mobile-app/.../AgentChannel.kt`; Test `test/{devices_screen_test,settings_app_test,settings_connection_test,reconnect_test,transfers_test}.dart`, `desktop-app/test/download_sink_windows_test.dart`

**Interfaces — Produces:**
- `meteredProvider`: `Provider<Future<bool> Function()>` (varsayılan `false`); mobil uygulama `io.rcontrol.mobile/agent` kanalında `network.metered` ile override eder (`ConnectivityManager.isActiveNetworkMetered`)
- `localAddressesProvider`: `FutureProvider.autoDispose<List<String>>` (IPv4; loopback ve `169.254.*` hariç)
- `localPortProvider`: `FutureProvider.autoDispose<int?>` (telefonda `AgentStatus.port`; PC'de Task 11'e kadar null)
- `WindowsDownloadSink({..., String? Function()? customDir})`

- [x] **Step 1:** Cihazlar kırmızı testleri: tür simgesi (`platform` yoksa genel cihaz simgesi), `StatusDot`, Ekran ve Dosyalar kısayolu doğru bölümü açar; `notSeen` cihaza dokunulunca yine bağlanır; altta eşleşmemiş cihazlar ve "Cihaz ekle"; üç nokta menüsü yok.
- [x] **Step 2:** Uygulama ve Bağlantı kırmızı testleri:
  - ad, açılış sayfası ve sıralama kaydedilir; `FilesTab` seçilen sıralamayla açılır
  - indirme klasörü yalnız PC'de; `finish` dosyayı seçilen klasöre taşır; klasör artık yoksa (`FileSystemException`) dosya İndirilenler'e gider ve aktarım satırı gerçek yeri gösterir
  - `autoReconnect: false`: kopmada zamanlayıcı kurulmaz, hata ekranında "Yeniden bağlan" görünür; `true`: bugünkü aralıklar
  - ölçülü ağda ve `askOnMobileData: true` iken yeni indirme veya yükleme "Mobil veri kullanılsın mı?" sorar; çoklu seçimde bir kez; "Vazgeç" kuyruğa eklemez; ağ türü okunamazsa sorulur
  - ölçülü ağda kopan aktarım kendiliğinden sürmez, "Sürdür" ile sorarak sürer
  - `localPortProvider` null iken Port satırı yok; adres bulunamazsa "Ağ bağlantısı yok"
- [x] **Step 3:** FAIL → uygulama → tam Dart doğrulaması ve `flutter build apk --debug` PASS. Commit `feat(rc_ui): yeni Cihazlar sayfası, Uygulama ve Bağlantı ayarları`

### Task 10: Ekran ve cihaz ayarları, görünüm çubuğu
**Files:** Create `screens/settings/{screen_settings,device_settings}.dart`; Modify `screen/{screen_tab,screen_view_screen,screen_top_bar,stats_overlay}.dart`; Test `test/{settings_screen_test,settings_devices_test,screen_view_test,screen_capture_test}.dart`

**Interfaces — Consumes:** Task 2 `AppPrefs`, Task 3 `rename`, `addAddress`, `removeAddress`. **Produces:** `ScreenQuality qualityFor(AppPrefs p, String deviceId)`

- [x] **Step 1:** Kırmızı testler:
  - kalite önceliği: cihaza özel → varsayılan → Orta; ekrandaki seçim yalnız o yayını etkiler
  - `startFullscreen` yayını tam ekran açar; `showStats: false` fps yazısını gizler; `touchMode` telefonda ilk kip olur ve çubuktan değişince hatırlanır
  - "Klavyeyi bırakma tuşu: Sağ Ctrl" yalnız PC'de ve yalnız gösterilir
  - cihaz ayarları: `192.168.1.300`, boş alan ve 0 veya 65536 portu reddedilir; port boşsa 47800; beşinci adresten sonrası "En çok 5 adres eklenebilir"; ek adres silinebilir
  - Görünen ad her yerde kullanılır, boş bırakılınca cihazın kendi adına döner; kaldırma onay ister ve Cihazlar'a döner
  - üst çubuk temada `hero` ve `onHero` renklerini kullanır; Faz 8 klavye yakalama, tam ekran ve Ctrl+Alt+Del testleri değişmeden geçer
- [x] **Step 2:** FAIL → uygulama → tam Dart doğrulaması PASS. Commit `feat(rc_ui): ekran ve cihaz ayarları`

### Task 11: Erişim ayarları ve ajan bilgisi
**Files:** Create `screens/settings/access_settings.dart`; Modify `screens/this_device/this_device_screen.dart`, `mobile-app/lib/{app,agent_header,screen_share_settings}.dart`, `packages/rc_core/lib/src/client/screen_models.dart`, `windows-agent/internal/server/admin.go`, `protocol/README.md` §5.3; Test `windows-agent/internal/server/admin_test.go`, `packages/rc_core/test/client/admin_client_test.dart`, `test/{settings_access_test,this_device_screen_test}.dart`, `mobile-app/test/app_test.dart`

**Interfaces — Produces:** `admin.settings.get` ve `.set` yanıtında `port` (int) ve `appVersion` (string); `AgentSettings.port` (`int?`), `AgentSettings.appVersion` (`String?`)

- [x] **Step 1:** Kırmızı testler:
  - Go: yanıtta dinlenen gerçek port ve `version.Version`; `admin.settings.set {port: 1}` tek başına `invalid_params`
  - Dart: alanlar yoksa null; varsa PC'de Port satırı görünür
  - PC erişim bölümü: kumanda iptali, yönetici onayı yöntemi, Ctrl+Alt+Del ve gösterge gizleme; telefonda uzaktan kontrol anahtarı, izinler, ekran paylaşımı, kumanda iptali
  - "Eşleştir" Bu cihaz sayfasını açar ve eşleştirmeyi başlatır
  - Bu cihaz sayfasında yalnız durum, bağlı kumanda sayısı, eşleştirme ve "Erişim ayarları" satırı var; hiçbir anahtar yok
  - hizmete ulaşılamıyorsa erişim bölümünde bugünkü hata ve "Yeniden dene"
- [x] **Step 2:** FAIL → uygulama → tam Dart doğrulaması, `go vet ./...` ve `go test ./...` PASS. Commit `feat(rc_ui): erişim ayarları tek yerde`

### Task 12: Hakkında ve günlük dışa aktarma
**Files:** Create `screens/settings/{about_settings,help_page}.dart`, `windows-agent/cmd/rc-service/export_logs.go`; Modify `windows-agent/cmd/rc-service/{cli,main}.go`, `desktop-app/windows/runner/flutter_window.{h,cpp}`, `screen/desktop_shell.dart`, `desktop-app/lib/desktop_shell_windows.dart`, `test/fakes.dart`; Test `windows-agent/cmd/rc-service/{cli,export_logs}_test.go`, `test/settings_about_test.dart`, `desktop-app/test/desktop_shell_windows_test.dart`

**Interfaces — Produces:**
- `rc-service export-logs <yeni zip yolu>`; `func exportLogs(logDir, target string) error`
- `enum LogExportResult { done, cancelled, failed, unavailable }`; `DesktopShell.exportLogs(String path) → Future<LogExportResult>`

- [x] **Step 1:** Go kırmızı testleri: zip yalnız `logDir` içindeki normal `*.log` dosyalarını içerir; açık (yazılan) günlük okunur; hedef zaten varsa hata verir ve dosya değişmez; `admin.token`, `config.json` ve kimlik dosyaları hiçbir durumda zip'te yok; bağlantı (symlink) atlanır; hata olursa yarım zip silinir; yol verilmezse kullanım hatası.
- [x] **Step 2:** Dart kırmızı testleri: sürüm `rcAppVersion`; hizmet "Çalışıyor" ve sürümü, ulaşılamazsa "Çalışmıyor"; lisans sayfası Manrope'u içerir; Yardım'da beş başlık (eşleştirme, bağlantı sorunları, ekran ve klavye, dosyalar, telefon izinleri); telefonda günlük satırı yok.
- [x] **Step 3:** Dart: "Dışa aktar" önce kayıt yerini sorar. `done` → "Günlük kaydedildi" ve yolu, "Klasörde göster" düğmesi; `cancelled` → sessiz; `failed` → hata; `unavailable` → satır pasif, "Kurulu sürümde kullanılabilir".
- [x] **Step 4:** FAIL → uygulama. C++: `ShellExecuteExW` ve `runas`; `rc-service.exe` yalnız uygulamanın üst klasöründe aranır (`{app}\app\rc_desktop.exe` → `{app}\rc-service.exe`); `ERROR_CANCELLED` → `cancelled`; bekleme arayüz iş parçacığını durdurmaz; yol Windows kurallarına göre tırnaklanır (sonu `\` olan ve boşluk içeren yol testte).
- [ ] **Step 5:** Tam Dart doğrulaması, `go test ./...`, `flutter build windows` → PASS (`flutter build windows` açık iş). Commit `feat(desktop-app): Hakkında sayfası ve günlüğü dışa aktarma`

### Task 13: Kalan ekranlar, erişilebilirlik ve görsel testler
**Files:** Modify `screens/{add_device_screen,sas_dialog}.dart`, `screens/panel/{files_tab,file_actions,transfers_sheet,power_section,audio_section,android_controls_section,system_cards}.dart`, `mobile-app/lib/{qr_scanner_page,permissions_screen}.dart`; Test `test/a11y_test.dart`, `test/golden/`

- [x] **Step 1:** Kırmızı testler (her sayfa × telefon 360×640 ve PC 1280×800):
  - `textContrastGuideline`, `androidTapTargetGuideline` (telefon) ve `labeledTapTargetGuideline`
  - metin ölçeği 2,0 iken ve PC 640×480 iken taşma hatası yok
  - PC'de menü, kutular ve ayarlar yalnız `Tab`, `Enter` ve ok tuşlarıyla kullanılabilir; odak görünür
  - `lib/` içinde `Colors.` ve `Color(0x` yalnız `theme/` ile ekran görünümünde (kaynak tarayan test)
- [x] **Step 2:** FAIL → kalan ekranlar yeni renk ve parçalara geçer → PASS.
- [x] **Step 3:** Görsel testler: Cihazlar, telefon ve PC Genel bakış, telefon menüsü, Ayarlar; Klasik aydınlık ve karanlık. Görseller taslaklarla yan yana incelenir, farklar bu dosyaya yazılır.
- [x] **Step 4:** Commit `feat(rc_ui): kalan ekranlar, erişilebilirlik ve görsel testler`

### Task 14: Kılavuz, sürüm ve doğrulama
- [x] **Step 1:** `docs/user-guide.md` yeni gezinme ve Ayarlar'a göre güncellenir. Sürüm `0.9.0` (`internal/version/version_test.go`'nun denetlediği bütün kaynaklar).
- [ ] **Step 2:** Tam doğrulama: tam Dart doğrulaması, `go vet` ve `go test ./...`, `agent-core` testleri, C++ test hedefi, `installer\build.ps1`, `flutter build apk --release`.
- [x] **Step 3:** Bağımsız inceleme (`main...phase-9-ui-redesign`); bulgular testle düzeltilir. Commit `docs(phase-9): kılavuz, sürüm 0.9.0 ve doğrulama`

### Task 15: Demo (kullanıcıyla)
- [ ] **Step 1:** Telefon: menü hareketi, geri tuşu, beş tema, izinler, mobil veri sorusu, gerçek yeniden bağlanma.
- [ ] **Step 2:** PC: yan menü, dar pencere, canlı kutular, ekran ve klavye yakalama, indirme klasörü, günlük dışa aktarma (UAC onayı ve iptali).
- [ ] **Step 3:** 0.8.0 üzerine güncelleme: eşleşmiş cihazlar, gizli dosya tercihi ve kumanda adı korunur.
- [ ] **Step 4:** Kapanış belgeleri; merge (`test`, sonra `main`) ve push yalnız kullanıcı onayıyla.

---

## İlerleme Notları

- **2026-12-22 — Plan yazıldı.** Uygulama başlamadı; ADR-0036 ve plan kullanıcı onayını bekliyor.
- Taslaktan farklar: ek adres silinebilir (yanlış yazılan adres kalıcı olmasın); "Yayın bilgisini göster" açık başlar (bugünkü davranış); günlük dışa aktarma yalnız PC'de.
- **2026-12-22 — Bulut ortamında başladı (Task 0).** Faz 8 `main`'de doğrulandı (`b94cf5b`). Bulut oturumu yalnız `claude/jolly-euler-nn6luj` dalına yazabildiği için çalışma orada. Ortam Linux, Flutter 3.50.2.
- **Başlangıç durumu (Linux):** `rc_core` 186, `rc_ui` 215, `mobile-app` 22 test geçiyor. `desktop-app` 12 geçiyor, 1 kalıyor (`partial file lives under partial root`: `\\` yol ayırıcısı, yalnız Windows'ta geçer). `windows-agent`: `GOOS=windows go vet ./...` temiz; Windows paketleri Linux'ta doğrudan koşmaz.
- Task 1: Manrope dosyaları GitHub deposu yerine Google Fonts'un resmî dağıtımından (fonts.gstatic.com, v23) alındı; bulut oturumunun GitHub erişimi yalnız bu depoya açık. Lisans metni aynı (OFL 1.1).
- Task 3: ağ durumu `ref.exists` yerine `openSessionsProvider` ile öğrenilir (oturum sağlayıcısı açılış ve kapanışı oraya yazar); amaç aynı: durum göstermek oturum başlatmaz, açık da tutmaz. Sahte ajan aynı `deviceId` ile duyuru yaparsa "Ağda" sayılmaz (parmak izi karşılaştırılır).
- Task 4: `NavNotifier.addBackHandler` eklendi; Dosyalar gibi kendi iç geri adımı olan bölümler geri tuşunu buradan önce alır. `deviceSections` etiketleri işlev olduğu için `const` değil `final`.
- Task 5: onay penceresi geri tuşuyla kapanmaz (yanıtsız istek kalmasın); yeni istek gelirse eskisinin penceresi kapanır, eski kod yenisinin yerine onaylanamaz.
- Task 7: eski panel dosyaları bu görevde silindi (masaüstü de `DevicePage` kullanıyor), Task 8 bekletilmedi. Kutuların altındaki metinler sabit kısa açıklama; "3 sürücü", "142 çalışıyor" için ek sorgu yapılmadı (Ses kutusu canlı yüzdeyi gösterir). Telefon tuşları izin yokken de açılır: düğmeler pasif ve erişilebilirlik nedeni yazılı.
- Task 9: Kuyrukta bekleyen aktarımlar da ölçülü ağa geçilince başlamaz ("Mobil veride bekletildi"); Wi‑Fi'de yeniden bağlanınca sürer. Seçilen indirme klasörü yoksa yeniden oluşturulmaz. `flutter build apk` bu ortamda yapılamadı (Android SDK indirilemiyor); Kotlin değişikliği (`network.metered`) derlenmedi — açık iş.
- Task 11: Windows ajanı anlık bağlı kumanda sayısını yerel kanalda bildirmiyor; PC'deki Bu cihaz sayfası eşleşmiş kumanda sayısını gösterir (telefonda bağlı sayı gösterilir).
- Task 12: "Dışa aktar" dosya adı yerine klasör sorar ve zamanlı yeni ad üretir (`RemoteControl-gunluk-….zip`): yönetici hakkıyla çalışan komut var olan dosyanın üzerine yazmaz. `flutter build windows` ve gerçek UAC sorusu Linux ortamında denenemedi — açık iş. Yapılanlar: Go testleri ve `log_export_test` Wine ile geçti, `flutter_window.cpp` mingw ile söz dizimi denetiminden geçti.
- Task 13: Erişilebilirlik testlerinin bulduğu ve düzeltilenler: bağlantı düğmesi yazısı 4,16–4,43:1 karşıtlıktaydı; yazı 2,0 iken bağlantı hatası ekranı ve seçenek düğmeleri taşıyordu. Taslaktan bilinçli farklar: PC Genel bakış kutuları üç sütun (ajanın bildirdiği cihaz bilgisi de kutu); Cihazlar sayfasında arama alanı ve cihaz başına üç nokta menüsü yok (seçenekler Cihaz ayarları'nda); başlıkta ayrı Kilitle düğmesi yok (Güç kutusunda). Görsel testlerde simgeler kare çizilir (test ortamında simge yazı tipi yok); görüntüler Linux'ta üretildi, %1 fark kabul edilir, Windows'ta ilk çalıştırma açık iş.

- **Task 14 doğrulaması (Linux):** `rc_core` 188, `rc_ui` 371, `mobile-app` 24 test geçti. `desktop-app` 18 geçti, 1 kaldı (başlangıçta da kalan, yalnız Windows'ta geçen test). `GOOS=windows go vet ./...` temiz; Wine'daki Go hataları başlangıçtakilerle aynı, `cmd/rc-service` bütünüyle geçti. C++ testleri (`key_capture_logic`, `log_export`) mingw ve Wine ile geçti. `agent-core` 228 test: ilk koşuda `fifth transfer → 429` bir kez düştü, sonraki üç koşuda geçti; bu fazda dokunulmayan kod, kararsız test.

## Açık İşler
Bulut oturumu Linux'ta çalıştı; aşağıdakiler burada derlenemedi ya da denenemedi.

- [ ] **Windows uygulaması:** `flutter build windows` (Task 12'nin C++ değişiklikleri dahil) ve `installer\build.ps1`.
- [ ] **Windows'ta testler:** `go test ./...` (Wine'da başlangıçtaki hatalar dışında yeni hata yok), `desktop-app` testleri (`partial file lives under partial root` yalnız Windows'ta geçer), `test/golden`.
  - `test/golden` Windows'ta ilk çalıştırmada 4 testte kaldı (%1,05–2,66 ham fark): yalnız harf kenarı yumuşatması farklı. Karşılaştırma düzeltildi; Windows test motoruyla Wine'da geçiyor, gerçek Windows'ta düzeltmeden sonra denenmedi.
- [x] **Android:** `flutter build apk --release` bulutta derlendi (0.9.0, `network.metered` dahil; ortama `dl.google.com` ve `jitpack.io` izni eklendi). Tek kullanımlık anahtarla imzalandı: telefona kurulacak APK kendi anahtarınızla yeniden derlenmeli.
- [ ] **Gerçek cihaz davranışı:** günlük dışa aktarmada UAC onayı ve iptali, klasör seçimi, tam ekran, klavye yakalama, telefon izinleri, mobil veri sorusu.
- [ ] **Task 15:** kullanıcıyla demo.
- [ ] **Faz 8:** iki PC'li demo (görev 11) hâlâ açık.

**Uygulama simgesi (2026-12-22, `feat/app-logo`):** kullanıcı 1 numaralı tasarımı seçti (lacivert zemin, beyaz imleç, mavi sinyal). Kaynak `branding/app-icon.svg`; `python branding/build_icons.py <klasör>` Windows `.ico` ve Android `mipmap` PNG'lerini üretir. Android uyarlanabilir simgesi `res/drawable/ic_launcher_foreground.xml`'dedir: çizim güvenli alana küçültüldü, Android 13+ tek renkli simge aynı çizimi kullanır. Tasarım değişirse ikisi birlikte güncellenir.

## Gözden Geçirme

**Bağımsız inceleme (2026-12-22):** iki ayrı inceleyici `b94cf5b..HEAD` farkını okudu; biri arayüzü ve durumu, diğeri ajanı, masaüstü, mobil kodu ve kılavuzu. Bulgular testle düzeltildi (`packages/rc_ui/test/review_fixes_test.dart` ve ilgili testler).

| Önem | Bulgu | Sonuç |
|---|---|---|
| Yüksek | "Tam ekran başlat" açıkken yayın, parola penceresi üstündeyken canlı olursa odağı alıyor ve tuşlar karşı PC'ye gidiyordu | Üstte pencere varken görüntü odağı ve klavyeyi almaz |
| Yüksek | Hizmet sonradan durunca Bu cihaz ve erişim sayfaları "çalışıyor" diyor, yeniden deneme sunmuyordu | Önce hataya bakılır |
| Yüksek | Bağlantı kopmadan (ör. VPN) mobil veriye geçilince süren aktarım durmuyordu | Aktarım sürerken 5 saniyede bir ağ türüne bakılır; ölçülüyse bekletilir, Wi-Fi'de sürer |
| Yüksek | Tercih deposu açılışta geç yanıt verirse ilk değişiklik bütün tercihleri siliyordu | Okunamayan kayıt yazmadan önce yeniden okunur |
| Orta | Eşleştirme sorusu açıkken yayın biterse uzak görünüm kapanmıyordu | Yalnız ilgili pencere kapatılır |
| Orta | Ses değişince Genel bakış eski değeri gösteriyordu | Değişiklikten sonra yenilenir |
| Orta | PC'deki İşlemler kutusu canlı değildi | Sistem bilgisiyle birlikte yenilenir |
| Düşük | Elle eklenen adres, yeni adres öğrenilince ilk düşendi | Birincil adresin ardına eklenir |
| Düşük | Gizli dosya tercihi kaydedilemezse geri dönmüyordu; aynı ayar Dosyalar menüsünde de vardı | Geri döner; ayar yalnız Ayarlar → Cihazlar'da |
| Düşük | Kapanırken yakalanan telefon menüsü gezinme durumuyla uyuşmuyordu | Durum birlikte güncellenir |
| Düşük | Yönetici haklarıyla çalışan günlük dışa aktarma, yarım dosyayı yoluyla siliyordu | Açık tutamaçla silinir |
| Düşük | Klasör seçme penceresi İngilizce başlıklıydı ve iki kez açılabiliyordu; indirme yolunda çift `\` | Düzeltildi |
| – | Kılavuzda beş yanlış ifade | Düzeltildi |

**Bilinen sınırlar:** Günlük, seçilen klasör başka yere bağlıysa (junction) oraya yazılır; var olan dosyanın üzerine hiç yazılmaz ve Windows onayı gerekir. Ağ sürücüsüne dışa aktarılamaz (yönetici oturumu kullanıcının bağladığı sürücüleri görmez); hata metni bunu söyler.
