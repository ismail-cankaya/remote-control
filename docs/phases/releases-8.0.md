# 8.x sürümleri

İlk açılış rehberi ve Yardım. Her sürüm bir öncekinin üstünde, kendi dalında yapılır. Hiçbiri yayımlanmadı. 8.0.0 – 8.2.0 `release/8` dalında toplandı, sonrakiler onun üstünde sürer.

İsmail'in isteğiyle 5.6.0'dan 8.2.0'a kadar hepsi 2027-01-02'de sırayla `test` ve `main`'e alındı. Cihaz denemeleri açık.

| Sürüm | Ne getirir | Dal | Derleme | ADR | Durum |
|---|---|---|---|---|---|
| 8.0.0 | İlk açılış rehberi | `feature/8.0.0-first-open-guide` | 163 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |
| 8.1.0 | Yardım: sayfa, Kurulum, Cihazlar ve bağlantı, Sorun çözme | `feature/8.1.0-help-center` | 164 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |
| 8.1.1 | Yardım: Ekran, Fare, klavye ve oyun kolu, Dosyalar | `feature/8.1.1-help-screen-and-files` | 165 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |
| 8.1.2 | Yardım: Uygulamalar, Ses ve güç, Telefon, Mesaj ve görüşme | `feature/8.1.2-help-apps-and-calls` | 166 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |
| 8.1.3 | Yardım: Dijital denge, Güvenlik ağı | `feature/8.1.3-help-balance-and-guard` | 167 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |
| 8.1.4 | Yardım: Güvenlik ve ayarlar | `feature/8.1.4-help-security-and-settings` | 168 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |
| 8.2.0 | Takıldığınız yerde yardım | `feature/8.2.0-help-where-you-are` | 169 | [0118](../adr/0118-drawn-help-pictures.md) | 👀 |

## 8.0.0 — İlk açılış rehberi

- [x] **1.** Yeni kurulumda dört sayfalık rehber açılır: hoş geldiniz, hangi cihaz yönetecek, neler yapabilirsiniz, ilk cihazınızı ekleyin
- [x] **2.** İlk sayfada dil değişir. **Geç** ilk üç sayfada durur, geri tuşu bir önceki sayfaya gider
- [x] **3.** Son düğme seçilen yöne göre **Cihaz ekle** ya da **Kodu göster** olur ve o sayfayı açar
- [x] **4.** Telefon yönetilecekse ve uzaktan kontrol kapalıysa önce sorulup açılır
- [x] **5.** Güncellenen, cihazı olan ya da başka cihazın yönettiği kurulumda rehber çıkmaz
- [x] **6.** Cihaz yokken **Cihazlar** sayfasında ekleme kartı, **Nasıl eklerim?** ve **Rehberi yeniden aç** durur. Son satır Yardım konularında da vardır
- [ ] Gerçek cihazda: yeni kurulumda rehberle ilk eşleşme, iki yönde

## 8.1.0 — Yardım

- [x] **1.** **Yardım** Ayarlar'ın en üstünde. Arama Türkçe harf ve büyük harf ayırmaz, internet gerektirmez
- [x] **2.** Her anlatımda adım adım resim, **Oynat**, cihaz etiketi, not, ilgili sayfayı açan düğme ve **Bunlara da bakın** var
- [x] **3.** Geniş ekranda liste solda, anlatım sağda
- [x] **4.** Kurulum (7), Cihazlar ve bağlantı (12), Sorun çözme (10)
- [x] **5.** Altta **Rehberi yeniden aç**, bilgisayarda **Sorun bildir** durur. Sorun bildir kaydı dosyaya alır, gönderilecek adres 8.2.0'da belli olacak
- [x] **6.** Cihazlar sayfasındaki **Nasıl eklerim?** eşleştirme anlatımını açar. Hakkında'daki eski beş konu kalktı
- [x] **7.** Testler her resmi iki dilde taşma, kesilme ve bölünen sözcük için denetler. Anlatımdaki düğme adlarının uygulamada var olduğu da denetlenir
- [ ] Gerçek cihazda: anlatımları izleyerek bir cihaz eklemek

## 8.1.1 — Yardım: Ekran, Fare, klavye ve oyun kolu, Dosyalar

- [x] **1.** Ekran (10): plandaki dokuz konu ve **Ekranı yakınlaştırmak** (7.8.0, 7.8.1)
- [x] **2.** Fare, klavye ve oyun kolu (7)
- [x] **3.** Dosyalar (10)

## 8.1.2 — Yardım: Uygulamalar, Ses ve güç, Telefon, Mesaj ve görüşme

- [x] **1.** Uygulamalar ve kısayollar (13)
- [x] **2.** Ses ve güç (6)
- [x] **3.** Telefonu bilgisayardan yönetme (9)
- [x] **4.** Mesaj ve görüşme (4): plandaki üç konu ve **Sormadan görüşme başlatmak** (7.9.0)
- [x] **5.** Geniş ekranda arama kutusu hep üstte durur, açılan başlık görünür yere kayar

## 8.1.3 — Yardım: Dijital denge, Güvenlik ağı

- [x] **1.** Dijital denge (22): plandaki 21 konu ve **Kapatmadan önce şifre sordurmak** (7.10.0, 7.10.1)
- [x] **2.** Güvenlik ağı (11)
- [x] **3.** Anlatımda geçen düğme adları iki paketin kendi metinleriyle test edilir

## 8.1.4 — Yardım: Güvenlik ve ayarlar

- [x] **1.** Güvenlik ve ayarlar (12)
- [x] **2.** Yardımın 13 başlığı tamamlandı

## 8.2.0 — Takıldığınız yerde yardım

- [x] **1.** Sayfa başlığının yanında küçük bir soru işareti durur. Başlığa dokununca o sayfanın anlatımı açılır, geri tuşu sayfaya döner
- [x] **2.** Ulaşılamayan, kimliği değişen, sizi tanımayan ya da kilitli cihazın hatasında **Ne yapabilirim?** düğmesi çözümün anlatımını açar. Ekran açılmadığında ve arka plan servisi durduğunda da vardır
- [x] **3.** Cihaz eklerken çıkan hatalarda ve alttaki kısa hata yazılarında da aynı düğme durur. Çözümü Yardım'da olmayan hatada çıkmaz
- [x] **4.** Yardımın altında tek satır **Sorun bildir**: adresi gösterir, dokununca kopyalar. Adres `packages/rc_ui/lib/src/help/report.dart` içindeki `kReportAddress`'tir. Boşken satır görünmez
- [ ] Sorun bildirme adresi seçilecek
- [ ] Gerçek cihazda: birkaç sayfada soru işareti, bilgisayar kapalıyken **Ne yapabilirim?**

8.1.0'da bilgisayardaki **Sorun bildir** satırı kaydı dosyaya alıyordu. O iş **Ayarlar → Hakkında** bölümünde durur, Yardım'daki satır adres seçilince geri gelir. Canlı ekranın tam ekran görünümünde soru işareti yoktur, anlatımı **Ekran** bölümünün başlığındadır.
