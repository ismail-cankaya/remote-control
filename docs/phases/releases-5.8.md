# 5.8 – 5.12 sürümleri

İsmail 2026-12-24'te listedeki beş işin sırayla yapılmasını istedi ("Öncelikle güvenlik ağı ile remote control kısmını birleştir … Ardından ise yukarıdaki planların hepsini yap. Tek seferde tüm işler bitsin ben yokum"). Geliştirme bulutta yapılır; ara kararlar ADR'dedir.

## Çalışma kuralları
- Her sürüm kendi `feature/<sürüm>-<ad>` dalında, bir öncekinin üstünde. İlk dal `fix/5.7.6-security-hardening` üstünden açıldı. `release/5`, `test` ve `main`'e alma kullanıcının onayını bekler.
- Bulutta denenemeyen her şey "Elle denenecekler"e yazılır.

## Sürümler

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 5.8.0 | Güvenlik ağı tek girişten: durum, kurma, kaldırma | `feature/5.8.0-network-guard-integration` | 109 | 0089 | 👀 |
| 5.9.0 | Telefonda çocuk modu | `feature/5.9.0-phone-child-mode` | 110 | 0090 | 👀 |
| 5.10.0 | Aramayı bilgisayardan yanıtlama ve reddetme | `feature/5.10.0-answer-calls-from-pc` | 111 | 0091 | 👀 |
| 5.11.0 | Arka planda Bluetooth klavye ve fare | `feature/5.11.0-background-bluetooth-input` | 112 | 0092 | 👀 |
| 5.12.0 | İngilizce arayüz | `feature/5.12.0-english-interface` | 113 | 0093 | 👀 |

## 5.8.0 — Güvenlik ağı uygulamanın parçası

- [x] **1.** Cihazlar sayfasında **Güvenlik ağı**: eşli cihazların kısa durumu, bu cihazın kurulumu
- [x] **2.** Uygulamadan kaldırma: `rc-service uninstall-network-guard`, Android'in kaldırma onayı
- [x] **3.** Bildirime dokununca o cihazın Güvenlik ağı bölümü

### Elle denenecekler
- [ ] Windows'ta **Kaldır**: yönetici onayı, sitelerin açılması, telefona "kaldırıldı" bildirimi
- [ ] Telefonda **Kaldır**: Android'in onayı; vazgeçince eklentinin kalması
- [ ] "Durdu" bildirimine dokununca doğru cihazın sayfası; uygulama kapalıyken de

## 5.9.0 — Telefonda çocuk modu

- [x] **1.** Karar mantığı ve süre: `agent-core/child/ChildMode.kt`
- [x] **2.** Kapatan ekran, parola tuşları, parmak iziyle çıkış
- [x] **3.** **Bu cihaz → Çocuk modu**: uygulamalar, süre, parola, başlatma

### Elle denenecekler
- [ ] **Samsung Kids:** önce onu deneyin; yetiyorsa bu modu kullanmanız gerekmez
- [ ] Gerçek telefonda: ana ekran, son uygulamalar, bölünmüş ekran, küçük pencere, bildirimden açılan uygulama
- [ ] Gelen arama, arama sırasında ekran, kilit ekranından acil arama; süre dolmuşken de
- [ ] Yanlış parola ve bekleme; parmak iziyle çıkış; telefonu yeniden başlatınca modun sürmesi
- [ ] İzinli uygulamada klavye, izin penceresi, tam ekran video
- [ ] Mod açıkken pil kullanımı

## 5.10.0 — Aramayı bilgisayardan yönetme

- [x] **1.** `call.answer`, `call.decline` ve `actions`; telefonda **Bilgisayardan yanıtlama** anahtarı
- [x] **2.** Arama şeridinde **Yanıtla** ve **Reddet**

### Elle denenecekler
- [ ] Gerçek aramada **Yanıtla** ve **Reddet**: Samsung telefon uygulaması, izin verilmişken ve verilmemişken
- [ ] WhatsApp araması; telefon kilitliyken de
- [ ] İkinci arama çalarken doğru aramanın yanıtlanması

## 5.11.0 — Arka planda Bluetooth klavye ve fare

- [x] **1.** Araştırma: Android'in kaydı silme eşiği ön plan servisine izin veriyor
- [x] **2.** **Arka planda bağlı kal** seçeneği, ön plan servisi, bildirimde sayfa tuşları

### Elle denenecekler
- [ ] Seçenek açıkken başka uygulamaya geçince ve ekran kapanınca bağlantının sürmesi (Samsung'da belirleyici deneme budur)
- [ ] Bildirimden **Önceki sayfa**, **Sonraki sayfa**, **Bağlantıyı kes**
- [ ] Bir saat arkada kalınca bağlantı ve pil; Samsung'un uygulama uyutması

## 5.12.0 — İngilizce arayüz

- [x] **1.** Ayarlar → Görünüm → **Dil**; bütün ekranların İngilizcesi
- [x] **2.** Android: bildirimler, ana ekran aracı, çocuk ekranı (`values-en`, `AppLanguage.kt`)
- [x] **3.** Windows: tepsi menüsü ve ajanın pencereleri (`internal/lang`, `admin.language.set`)

### Elle denenecekler
- [ ] Windows'ta dili değiştirince tepsi menüsü, karartma ekranı, süre uyarısı, görüşme sorusu ve "ekranınız izleniyor" yazısı; bilgisayar yeniden başlayınca da
- [ ] Telefonda dili değiştirince ana ekran aracı ve sonraki bildirimler; uygulama kapalıyken gelen uyarı
- [ ] İngilizcede küçük telefonda ve büyük yazı boyutunda taşan metin
- [x] C++ tarafının derlenmesi (tepsi) ve `tray_test` (2026-12-25)

## 5.12.1 — Güvenlik ağı ekranlarının İngilizcesi

- [x] **1.** `netguard_ui` 1.1.0: sayfa uygulamanın dilinde; kuralları cihazdaki Güvenlik ağı uygulaması yönetiyorsa yönetici düğmeleri görünmez

Kurulan motor 1.0.0'da kaldı: 1.0.1 ve 1.1.0 daha yayımlanmadı, uygulama yalnız yayımlanmış ve doğrulanmış dosyayı kurar. (6.4.3'te 1.1.0'a bağlandı.)

### Elle denenecekler
- [ ] İngilizcede Güvenlik ağı sayfası, site ekleme ve kurma onayı
- [ ] Güvenlik ağı uygulamasından telefonu yönetici yapma ve geri alma
