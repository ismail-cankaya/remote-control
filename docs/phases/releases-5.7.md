# 5.7 sürümleri — Güvenlik ağı

İsmail 2026-12-24'te planı ve on adımı verdi. Motor, kurallar ve yönetim ekranları [network-guard](https://github.com/ismail-cankaya/network-guard) deposundadır; burada yalnız eşleşme, parola ve köprü vardır. Çalışma kuralları ve bulut ortamı: [5.6 sürümleri](releases-5.6.md).

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 5.7.1 | Windows köprüsü, yönetici seçimi, parola, durdu bildirimi | `feature/5.7.1-network-guard-bridge` | 103 | 0085 | 👀 |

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
