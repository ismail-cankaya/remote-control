# 5.7 sürümleri — Güvenlik ağı

İsmail 2026-12-24'te planı ve on adımı verdi. Motor, kurallar ve yönetim ekranları [network-guard](https://github.com/ismail-cankaya/network-guard) deposundadır; burada yalnız eşleşme, parola ve köprü vardır. Çalışma kuralları ve bulut ortamı: [5.6 sürümleri](releases-5.6.md).

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 5.7.1 | Windows köprüsü, yönetici seçimi, parola, durdu bildirimi | `feature/5.7.1-network-guard-bridge` | 103 | 0085 | 👀 |
| 5.7.2 | Güvenlik ağı sayfası: kip, site ekleme ve çıkarma, kapatılan siteler, yönetici | `feature/5.7.2-network-guard-screens` | 104 | 0086 | 👀 |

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
