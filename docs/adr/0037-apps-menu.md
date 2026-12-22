# ADR-0037: Uygulamalar menüsü (açma, pencereler arası geçiş, kapatma)

- **Durum:** Kabul (kullanıcı, 2026-12-22)
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı
- **Güncelleme (2026-12-23, 1.4.2):** kullanıcının isteğiyle İşlemler ayrı bölüm olmaktan çıktı, Uygulamalar'ın ikinci görünümü oldu (**Uygulamalar | İşlemler**). Bölüm her açılışta Uygulamalar ile başlar. PC'deki Genel bakış'ta canlı İşlemler kutusu durur, **Tümü** bu görünümü açar. Uygulama yeteneği olmayan eski ajanda yalnız İşlemler görünür.

## Bağlam
Kullanıcı isteği: "Uygulama menüsünde bilgisayarımda yüklü olan uygulama ve oyunlar gözüksün. Üst kısımda açık olan uygulamalar gözükebilir ve sekmeler arası geçişler yapılabilir. Aşağıda ise Başlat menüsü gibi uygulamalar kısmı olabilir."

Bugün uzaktan uygulama açılamıyor; İşlemler sayfası yalnız zorla sonlandırıyor. Kısıtlar:
- Servis Session 0'da ve SYSTEM olarak çalışır; pencere göremez, uygulama açamaz. Kullanıcı oturumundaki yardımcı (`rc-session`, ADR-0020) kullanıcının **yükseltilmemiş** hesabıyla çalışır.
- Windows, arka plandaki bir programın başka pencereyi öne getirmesini kısıtlar; yükseltilmiş pencerelere yükseltilmemiş programın mesajları ulaşmaz (UIPI, ADR-0028).
- Bir mesaj en çok 1 MiB; yardımcı isteği 5 sn'de yanıtlanmalı.
- Her oyunun Başlat menüsünde kısayolu yoktur.

## Karar
1. **Kapsam: Windows PC.** Android'de bölüm görünmez. Yeni bölüm Faz 9'un tek bölüm listesine eklenir (ADR-0036 §2); kutusu ve menü satırı iki kumandada da oluşur.
2. **Sayfa düzeni.** Üstte **Açık** pencereler, altta **Uygulamalar**: aranabilir, alfabetik, simgeli. Açık satıra dokunmak o pencereye geçer.
3. **Uygulama kaynakları.** Üçü birleştirilir, yinelenen kayıt teke iner:
   - **Başlat menüsü ve Microsoft Store:** Windows'un `shell:AppsFolder` listesi. Kaldırma, yardım ve belge kısayolları elenir.
   - **Steam:** kütüphane dosyaları (`libraryfolders.vdf`, `appmanifest_*.acf`); açma `steam://rungameid/<sayı>`.
   - **Epic Games:** kurulum bildirimleri (`*.item`); açma Epic'in kendi bağlantısıyla.
   - Diğer mağazaların oyunları Başlat menüsünde kısayolu varsa görünür. Diskte rastgele `.exe` aranmaz: kurulum araçları ve yardımcı programlarla dolu, güvenilmez bir liste çıkar.
4. **Açma yalnız listeden.** Kumanda yol ya da komut değil, listedeki kimliği gönderir. Yardımcı kimliği kendi listesinde bulur; yoksa `invalid_params`. Argüman kabul edilmez.
5. **Yetki.** Uygulama oturumdaki kullanıcının normal hakkıyla açılır. Yönetici hakkı isteyen uygulamada Windows onayı PC'de çıkar; uzaktan atlanmaz. Kullanıcı oturumu yoksa bölüm nedeniyle birlikte pasiftir.
6. **Açık pencereler.** Görev çubuğunda görünecek üst pencereler listelenir. Pencere kimliği tutamaç, işlem numarası ve işlem başlangıcından oluşur; geçişte ve kapatmada yeniden denetlenir. Böylece eski listeden yanlış pencereye işlem yapılmaz.
7. **Kapatma.** Pencerenin çarpısına basmakla aynıdır (`WM_CLOSE`): uygulama "kaydedilsin mi?" diye sorabilir ve açık kalabilir. Kumanda pencerenin kapandığını varsaymaz, listeyi yeniler. Zorla sonlandırma yalnız İşlemler sayfasında kalır.
8. **Yönetici olarak çalışan pencereler** listelenir. Geçiş ya da kapatma mümkün değilse işlem `permission_denied` döner ve nedeni yazılır; SYSTEM yardımcısıyla aşılmaz.
9. **Sabitleme.** Kullanıcı uygulamaları yıldızlar; sabitlenenler Uygulamalar'ın başında ve Genel bakış kutusunda görünür. Cihaz başına kumanda tercihlerinde (`AppPrefs`) saklanır; başka kumandaya geçmez.
10. **Protokol.** Yeni metotlar: `app.list`, `app.icons`, `app.launch`, `window.list`, `window.activate`, `window.close`. Yeni yetenekler: `app.launch`, `window.control`. Protokol sürümü artmaz: eski ajan yetenekleri bildirmez, bölüm görünmez.
11. **Simgeler** listeden ayrı, görünen satırlar için parça parça istenir ve kumandada yalnız bellekte tutulur.
12. **Güvenlik.** Yalnız eşleşmiş kumanda kullanır; ek izin anahtarı yoktur (işlem sonlandırma ve güç eylemleriyle aynı). Servis günlüğüne açılan uygulamanın kimliği yazılır, pencere başlığı yazılmaz.

## Değerlendirilen Alternatifler
- **Yalnız Başlat menüsü klasörlerini taramak:** basit; Store uygulamalarını ve kısayolu olmayan oyunları kaçırır.
- **Kayıt defterindeki "yüklü programlar" listesi:** nasıl açılacağını söylemez; güncelleme ve sürücü paketleriyle doludur.
- **Kumandadan yol veya komut kabul etmek:** esnek; fiilen uzak terminal olur, ayrı bir güvenlik kararı gerekir.
- **Görev Görünümü ya da Alt+Tab göndermek:** liste göstermez, yanlış pencereye geçebilir.
- **Android'i de eklemek:** arka plandan uygulama açma erişilebilirlik iznine bağlı, kapatmanın güvenilir yolu yok. Sonraki adıma bırakılır.
- **Sık kullanılanları kendiliğinden sıralamak:** kullanım kaydı tutmayı gerektirir, liste yer değiştirir.

## Sonuçlar
- Olumlu: uygulama ve oyunlar ekranı açmadan başlatılır; pencere geçişi tek dokunuştur.
- Olumsuz / maliyet: Steam ve Epic dosya biçimleri belgelenmiş bir arayüz değildir, değişirse o kaynak listeden düşer (diğerleri çalışır). Öne getirme Windows kısıtına takılabilir; gerçek PC'de henüz denenmedi (plan, Task 1).
- Gizlilik: açık pencere başlıkları kumandada görünür. Bugün yalnız etkin pencerenin başlığı görünüyor.
- Etkilenen projeler: `windows-agent`, `protocol`, `packages/rc_core`, `packages/rc_ui`.
