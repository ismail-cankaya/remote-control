# 6.x sürümleri

İsmail 2026-12-25'te beş yeni özelliğin v6 olarak, tek seferde yapılmasını istedi ("Bu kısımlar v6 olarak yapmanı istiyorum. Daha sonra hem bu kısımları deneyeceğim hem de v6 yı deneyeceğim. Tek seferde yapmanı istiyorum"). Geliştirme bulutta yapılır; ara kararlar ADR'dedir.

## Çalışma kuralları
- `release/6`, `feature/5.12.1-network-guard-english` üstünden açıldı; 5.7.6 – 5.12.1'in hepsini içerir. Her sürüm kendi `feature/<sürüm>-<ad>` dalında yapılır, bitince `release/6`'ya alınır. `release/5`, `test` ve `main`'e alma kullanıcının onayını bekler.
- Hiçbir sürüm yayımlanmadı. Bulutta denenemeyen her şey "Elle denenecekler"e yazılır.

## Sürümler

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 6.0.0 | Uygulama içinden güncelleme | `feature/6.0.0-in-app-update` | 115 | 0094 | 👀 |
| 6.1.0 | Klasör eşitleme | `feature/6.1.0-folder-sync` | 116 | 0095 | 👀 |
| 6.2.0 | Ekran kaydı | `feature/6.2.0-screen-recording` | 117 | 0096 | 👀 |
| 6.3.0 | Misafir erişimi | `feature/6.3.0-guest-access` | 118 | 0097 | 👀 |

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

## 6.1.0 — Klasör eşitleme

- [x] **1.** Bilgisayar: listeleme, özet, çöpe taşıma ve eski hâli saklayarak değiştirme uçları
- [x] **2.** Telefon: üç yönlü karşılaştırma, çöp, çakışma, toplu silmede durma, kaldığı yerden sürme
- [x] **3.** **Klasör eşitleme** bölümü, **Şimdi eşitle** servisi, ev ağında kendiliğinden

Kotlin motoru gerçek Go uçlarıyla (wine altında) uçtan uca denendi: ilk birleştirme, çakışma, iki yönde silme ve değiştirme doğru çalıştı.

### Elle denenecekler
Önce önemsiz dosyalarla dolu küçük bir deneme klasörü kullanın.
- [ ] Klasör ekleme: telefonun klasör seçicisi, bilgisayardaki klasör, ilk birleştirme
- [ ] Telefonda ve bilgisayarda birer dosya ekleme, değiştirme, silme → **Şimdi eşitle** → ötekine geçmesi; eski hâllerin `Silinenler (Remote Control)` içinde olması
- [ ] Aynı dosyayı iki yanda da değiştirme → iki sürümün de kalması
- [ ] Bilgisayardaki klasörün içini tamamen boşaltma → eşitlemenin durup sorması; **Geri kopyala**
- [ ] Bilgisayardaki klasörü yeniden adlandırma → "klasör bulunamadı", telefonda hiçbir şeyin silinmemesi
- [ ] Ev ağında kendiliğinden: telefonda dosya ekleyip uygulamayı kapatma; bilgisayarda ekleyip bekleme
- [ ] SD karttaki klasör; büyük bir video eşitlenirken Wi-Fi'ı kapatıp açma

## 6.2.0 — Ekran kaydı

- [x] **1.** Bilgisayar: `screen.record`, `record` kanalı, gizlenemeyen "KAYDEDİLİYOR" göstergesi, denetim günlüğü
- [x] **2.** Telefon: donanım kodlayıcısından kareleri alma, bildirimde ve ekranda kayıt yazısı
- [x] **3.** İzleyen: kaydet düğmesi, süre, MP4 yazıcı, yayın bitince kendiliğinden saklama

Üretilen MP4, ffprobe ve ffmpeg ile denendi: kare sayısı, süre ve her karenin görüntüsü kaynakla aynı. Kayıt kanalı gerçek WebRTC bağlantısı üzerinden sınandı.

### Elle denenecekler
- [ ] Telefondan bilgisayarı izlerken **Ekranı kaydet** → bilgisayarda "KAYDEDİLİYOR" yazısı → durdurma → videoyu telefonda açma
- [ ] Bilgisayardan telefonu izlerken aynısı; telefonda bildirim ve kısa yazı; videoyu Windows'ta açma
- [ ] "Yönetici olarak bağlan" ile göstergesiz izlerken kayda başlama → yazının gelmesi, durunca gitmesi
- [ ] Kayıt sırasında telefonu döndürme → iki dosya
- [ ] Kayıt sırasında Wi-Fi'ı kapatma → o ana kadarki videonun açılması
- [ ] Telefonda bildirimler kapalıyken kaydın reddedilmesi
- [ ] Kamera yayını sürerken telefonun ekranını izleme ve kaydetme (ekran artık ayrı bir WebRTC fabrikası kullanıyor)

## 6.3.0 — Misafir erişimi

- [x] **1.** Bilgisayar: süreli kayıt, izin listesi, girişin atılması, süre bitince kapanma, denetim günlüğü
- [x] **2.** Telefon ajanı: aynı kurallar, her yayında telefonun sahibinin onayı
- [x] **3.** Misafir kodu ve süre seçimi, kalan süre, misafirin sade cihaz sayfası

### Elle denenecekler
İkinci bir telefon ya da bilgisayar gerekir.
- [ ] Bilgisayarda 15 dakikalık misafir kodu → ikinci telefondan bağlanma → yalnız **Yayını başlat** görünmesi, dokunmanın işe yaramaması, göstergede "(misafir)" yazması
- [ ] Telefonda misafir kodu → izleyen her başlattığında telefonda onay sorulması
- [ ] Süre dolunca görüntünün kapanması ve listeden silinmesi; süre dolmadan **İptal et**
- [ ] Misafir bağlıyken bilgisayarı yeniden başlatma → kalan sürenin sürmesi
- [ ] Zaten eşleşmiş telefonla misafir kodunu girme → "zaten eşleşmiş"; eski yetkisinin kalması
- [ ] Sıkı modda misafir kodunun reddedilmesi
