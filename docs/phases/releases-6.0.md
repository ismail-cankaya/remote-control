# 6.x sürümleri

İsmail 2026-12-25'te beş yeni özelliğin v6 olarak, tek seferde yapılmasını istedi ("Bu kısımlar v6 olarak yapmanı istiyorum. Daha sonra hem bu kısımları deneyeceğim hem de v6 yı deneyeceğim. Tek seferde yapmanı istiyorum"). Geliştirme bulutta yapılır; ara kararlar ADR'dedir.

## Çalışma kuralları
- `release/6`, `feature/5.12.1-network-guard-english` üstünden açıldı; 5.7.6 – 5.12.1'in hepsini içerir. Her sürüm kendi `feature/<sürüm>-<ad>` dalında yapılır, bitince `release/6`'ya alınır. `release/5`, `test` ve `main`'e alma kullanıcının onayını bekler.
- Hiçbir sürüm yayımlanmadı. Bulutta denenemeyen her şey "Elle denenecekler"e yazılır.

## Sürümler

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 6.0.0 | Uygulama içinden güncelleme | `feature/6.0.0-in-app-update` | 115 | 0094 | 👀 |

## 6.0.0 — Uygulama içinden güncelleme

- [x] **1.** İmzalı sürüm bildirimi: `installer/ReleaseTool.java`, `installer/release.ps1`, ortak örnek `protocol/vectors/update`
- [x] **2.** Windows: `rc-service check-update`, `install-update`, `update-status`; sessiz kurulum ve uygulamanın yeniden açılması
- [x] **3.** Telefon: bildirimi kendi imza sertifikasıyla doğrulama, APK'yı denetleyip kurma
- [x] **4.** Cihazlar sayfasında haber kartı, Ayarlar → Hakkında'da **Güncelleme**

### Elle denenecekler
- [ ] Yayımlanmış sürüm yokken Ayarlar → Hakkında: "Henüz yayımlanmış bir sürüm yok"
- [ ] `key.properties` olmadan derlenen kopyada "kendini güncelleyemez" yazısı
- [ ] İlk yayından sonra: Windows'ta **Kur** → yönetici onayı → uygulamanın kapanıp yeni sürümle açılması; eşleşmelerin kalması
- [ ] İlk yayından sonra: telefonda **Kur** → yükleme izni → Android'in onayı → yeni sürüm
- [ ] `installer/release.ps1`: bulutta PowerShell ve Inno Setup yoktu, betik çalıştırılmadı
- [ ] C++ tarafının derlenmesi (`flutter_window.cpp`)
