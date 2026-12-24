# 5.7 sürümleri — Güvenlik ağı

İsmail 2026-12-24'te planı ve on adımı verdi. Motor, kurallar ve yönetim ekranları [network-guard](https://github.com/ismail-cankaya/network-guard) deposundadır; burada yalnız eşleşme, parola ve köprü vardır. Çalışma kuralları ve bulut ortamı: [5.6 sürümleri](releases-5.6.md).

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 5.7.1 | Windows köprüsü, yönetici seçimi, parola, durdu bildirimi | `feature/5.7.1-network-guard-bridge` | 103 | 0085 | 👀 |
| 5.7.2 | Güvenlik ağı sayfası: kip, site ekleme ve çıkarma, kapatılan siteler, yönetici | `feature/5.7.2-network-guard-screens` | 104 | 0086 | 👀 |
| 5.7.3 | Android köprüsü, telefonda ebeveyn parolası, saatler, süreli izin, profil, ortak kurallar | `feature/5.7.3-android-guard-bridge` | 105 | 0087 | 👀 |
| 5.7.4 | Uygulamadan kurma ve güncelleme, dosya doğrulama | `feature/5.7.4-network-guard-install` | 106 | 0088 | 👀 |
| 5.7.5 | Güvenlik ağı 1.0.0 motoru ve ekranları | `feature/5.7.5-network-guard-1.0` | 107 | — | 👀 |
| 5.7.6 | Sağlamlaştırma: eşleştirme iptali, indirilen adlar, korunan klasör, uzun adlar | `fix/5.7.6-security-hardening` | 108 | — | 👀 |

## 5.7.1 — Windows köprüsü

- [x] **1.** Köprü: bağlantı, sürüm karşılaştırma, eşleşmiş cihazlar, ekrandaki kişi
- [x] **2.** `netguard.*` metotları, bağlantı başına kanıt (parola, parmak izi), denetim günlüğü
- [x] **3.** Durdu ve kaldırıldı bildirimi, yalnız yöneticilere
- [x] **4.** Protokol §5.24, sözleşmenin örnekleri, ADR-0085, test

Arayüz bu sürümde yoktur; sayfa 5.7.2'de gelir.

### Sonuç
- Köprü paketi Linux'ta `-race` ile 20 kez, gerçek motor çekirdeğiyle de geçti. Motor `NETGUARD_ENGINE` ile verilir (network-guard `cmd/netguard-testengine`); verilmezse o test atlanır.
- Windows paketleri Wine'da: yeni testlerin hepsi geçti. Kalanlar bu daldan önce de kalıyordu; Wine eksikleri: yeniden bağlama noktaları ve izin listeleri, işlem adları, ekran yayını, pano ([5.6'daki tablo](releases-5.6.md)).
- `agent-core` 357 test geçti; Android uygulaması derlendi (bulutta SDK ile). `rc_core` geçti. `rc_ui`'da yalnız `phone_bluetooth_light.png` kaldı (bu ortamın yazı çizimi).

### Elle denenecekler
- [ ] Motor kuruluyken `device.capabilities` içinde `netguard: available` (sayfa 5.7.2'de)
- [ ] Hizmet durdurulunca 90 saniye sonra yalnız yönetici telefona bildirim
- [ ] Yerel kanalın SYSTEM denetimi gerçek Windows hizmetleri arasında

## 5.7.2 — Güvenlik ağı sayfası

- [x] **1.** `netguard_ui` paketi sabit commit ile, bağlantı ve parmak izi
- [x] **2.** Cihaz bölümü, genel bakış kutusu, bilgisayarın ayarlarında yönetici seçme
- [x] **3.** "Güvenlik ağı durunca" bildirimi ve sayfadaki önerisi
- [x] **4.** Kılavuz, ADR-0086, test

### Sonuç
- Yeni testler (`network_guard_test`), `rc_core` ve `rc_ui` geçti; yalnız `phone_bluetooth_light.png` kaldı (5.7.1'deki neden). `desktop-app` ve `mobile-app` hatasız çözümlendi.
- Köprü, network-guard d19887b'nin motoru ve örnekleriyle yeniden geçti. Köprü `netguard.check`'i ve `managers.set`'in `role` alanını da iletir; motorun sonraki sürümleri kullanır.

### Elle denenecekler
- [ ] Bilgisayarın başında yönetici seçme, telefonda sayfayı parolayla ve parmak iziyle açma
- [ ] Site kapatma ve açma; "gönderildi" ile "uygulandı" arasındaki geçiş
- [ ] Bilgisayar uygulamasında ve telefonda koyu tema, büyük yazı

## 5.7.3 — Android köprüsü

- [x] **1.** `agent-core`'da köprü, kanıt, ebeveyn parolası, denetim günlüğü; uygulamada Binder bağlantısı
- [x] **2.** Android ajanında `/alerts` (yalnız `guard`), `netguard` ve `alerts.watch` yetenekleri
- [x] **3.** Telefonun başındaki sayfa: parola, yönetici, VPN izni
- [x] **4.** `netguard_ui` 0.7.0: saatler, süreli izin, çocuk profili, yalnız izinliler, önlemler, yedek yönetici, ortak kurallar; bekleyen değişiklikler saklanır
- [x] **5.** Protokol §5.24 ve §13, kılavuz, ADR-0087, test

### Sonuç
- `agent-core` 362 test geçti (sözleşmenin bütün örnekleri ve ajanda uçtan uca akış dahil); Android uygulaması derlendi. Binder'ın iki ucu birlikte denenmedi, yalnız derlendi.
- `mobile-app` 38 test geçti. `rc_ui`'da yalnız `phone_bluetooth_light.png` kaldı (5.7.1'deki neden). `desktop-app`'ta önceden de kalan iki Windows testi kaldı (`file_opener_windows`, `download_sink_windows`).

### Elle denenecekler
Motorun kendi listesi: [network-guard](https://github.com/ismail-cankaya/network-guard/blob/feature/0.7-android-engine/docs/manual-tests.md).

- [ ] Aynı anahtarla imzalı iki APK: telefonda **Ayarlar → erişim** sayfasında Güvenlik ağı satırı görünüyor
- [ ] Telefonun başında parola koyma, VPN izni, yönetici seçme; başka telefondan ve bilgisayardan site kapatma
- [ ] Yanlış parolayla bekleme, parmak iziyle açma
- [ ] Başka bir VPN açınca ve motor kaldırılınca yönetici telefona bildirim
- [ ] Çevrimdışı cihaza değişiklik: "Bekliyor", cihaz gelince gönderiliyor
- [ ] Bir kuralın hem bilgisayara hem telefona gitmesi

## 5.7.4 — Uygulamadan kurma

- [x] **1.** `rc-service install-network-guard` ve `network-guard-status`; SHA-256 denetimi
- [x] **2.** Android'de indirme, imza denetimi, Android'in kurma onayı
- [x] **3.** Ayarlarda kurma ve güncelleme kartı
- [x] **4.** Kılavuz, ADR-0088, test

### Sonuç
- İndirme ve doğrulama Go testlerinde sahte sunucu ve sahte Windows ile geçti. Android tarafı derlendi, kurma akışı denenmedi.
- `rc_ui`, `mobile-app` ve `windows-agent` testleri geçti; kalan, 5.7.1'de de kalan `phone_bluetooth_light.png`.
- `desktop-app/windows/runner` değişikliği bulutta derlenemez; ilk Windows derlemesinde görülecek.

### Elle denenecekler
- [ ] Windows sürümünün derlenmesi
- [ ] Motor yayımlandıktan sonra bilgisayarda ve telefonda **Kur**; onayı reddetme; internet yokken
- [ ] Eski motor kuruluyken **Güncelle**; kurallar kalıyor

## 5.7.5 — Güvenlik ağı 1.0.0

- [x] **1.** `netguard_ui` ve kurulan motor 1.0.0 ([network-guard `release/1.0`](https://github.com/ismail-cankaya/network-guard/tree/release/1.0)); sözleşme değişmedi
- [x] **2.** Kılavuz bağlantıları

Köprü, 1.0.0 motorunun çekirdeğiyle yeniden geçti. **Kur**'un çalışması için önce [v1.0.0 yayımlanmalı](https://github.com/ismail-cankaya/network-guard/blob/release/1.0/docs/release.md); elle denenecekler 5.7.4'tekilerle aynıdır.

## 5.7.6 — Sağlamlaştırma

- [x] **1.** Eşleştirme kaldırılınca kumandanın istekleri, dosya aktarımları ve yayını hemen biter (Windows ve Android); bağlantının kapanışı beklenmez
- [x] **2.** Tek dosya indirmede de ad temizlenir ([ADR-0057](../adr/0057-file-search-and-folder-download.md) md. 11)
- [x] **3.** Ajanın klasörünü içeren klasör silinemez, geri dönüşüme gönderilemez, adı değiştirilemez ([ADR-0023](../adr/0023-file-system-access-scope.md))
- [x] **4.** Windows'ta dosya adı sınırı bayt değil 255 karakterdir; uzun Türkçe adlar kabul edilir

### Elle denenecekler
- [ ] Dosya inerken ve ekran açıkken eşleştirmeyi kaldırma: hem bilgisayar hem telefon ajanında aktarım ve yayın kesiliyor, kumandada "eşleştirme iptal edilmiş" görünüyor
- [ ] Telefondan bilgisayara, bilgisayardan telefona tek dosya ve klasör indirme
- [ ] Uzun Türkçe adlı dosyayı bilgisayara yükleme, adını değiştirme, silme
