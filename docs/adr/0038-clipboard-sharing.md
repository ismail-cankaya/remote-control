# ADR-0038: Pano paylaşımı (cihazlar arasında kopyala ve yapıştır)

- **Durum:** Kabul (kullanıcı, 2026-12-22)
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı
- **Güncelleme:** 1, 2, 4 (soru sorma) ve 7. maddelerin yerine [ADR-0043](0043-automatic-clipboard-sync.md) geçti: eşitleme kendiliğindendir.

## Bağlam
Kullanıcı Faz 11 için pano paylaşımını seçti. Beklenen: telefonda kopyalananı bilgisayara yapıştırmak, tersi de olmak üzere.

Kısıtlar:
- **Android panoyu arka planda okutmaz.** Android 10'dan beri yalnız odaktaki uygulama ve varsayılan klavye okuyabilir ([Android 10 gizlilik değişiklikleri](https://developer.android.com/about/versions/10/privacy/changes)). En düşük sürümümüz Android 10 olduğu için kısıt her telefonda geçerlidir. Ön plan servisi istisnalar arasında yazmaz.
- **Android okumayı gösterir.** Android 12'den beri başka uygulamanın kopyaladığını okuyunca sistem genellikle "… panonuzdan yapıştırdı" yazar; Android 13'ten beri kopyalamada önizleme çıkar. Hassas içerik `EXTRA_IS_SENSITIVE` ile işaretlenirse önizlemede görünmez ([Kopyala ve yapıştır](https://developer.android.com/develop/ui/views/touch-and-input/copy-paste)).
- **Arka planda panoya yazma** belgede ne izinli ne yasak olarak geçer; gerçek telefonda denenmeli.
- **Windows'ta pano kullanıcı oturumuna aittir.** Servis (Session 0) erişemez, yardımcı (`rc-session`, ADR-0020) erişir. Pano başka programda açıkken `OpenClipboard` başarısız olur ([OpenClipboard](https://learn.microsoft.com/windows/win32/api/winuser/nf-winuser-openclipboard)).
- **Windows'ta hassas içerik işareti** üç kayıtlı biçimdir: `ExcludeClipboardContentFromMonitorProcessing`, `CanIncludeInClipboardHistory` = 0, `CanUploadToCloudClipboard` = 0 ([Pano biçimleri](https://learn.microsoft.com/windows/win32/dataxchg/clipboard-formats)). İşareti koymak kopyalayan programa bağlıdır; koymayan programın parolası ayırt edilemez.
- Bir mesaj en çok 1 MiB; yardımcı isteği 5 sn'de yanıtlanmalı.

## Karar
1. **Elle aktarım.** Kumandada iki düğme vardır: **Gönder** (bu cihazın panosu → uzak cihaz) ve **Al** (uzak cihazın panosu → bu cihaz). Pano kendiliğinden okunmaz, izlenmez ve eşitlenmez. Aktarım panoyu değiştirir; yapıştırmayı kullanıcı yapar.
2. **Yönler.** Panoyu okuyan taraf Android ise uygulama ekranda olmalıdır:

   | Kumanda → uzak cihaz | Gönder | Al |
   |---|---|---|
   | Telefon → PC | ✅ | ✅ |
   | PC → PC | ✅ | ✅ |
   | PC → telefon | ✅ (gerçek telefonda denenecek) | ❌ Android izin vermez |

   PC'den telefon yönetilirken **Al** gösterilmez; yerine "Telefondaki uygulamadan Gönder'e basın" yazılır. Bunun için telefonun da o PC ile eşleşmiş olması gerekir.
3. **İçerik: yalnız düz metin**, en çok 128 KiB (UTF-8). Resim ve dosya için Dosyalar bölümü vardır; biçimli metin (HTML, RTF) düz metne iner. Sınır, metnin JSON'da en çok 6 kat büyüse bile 1 MiB'ı aşmaması için seçildi. Uzun metin kesilmez, reddedilir.
4. **Hassas içerik.** Kaynak pano işaretliyse içerik hemen aktarılmaz: "Bu içerik parola olabilir. Yine de aktarılsın mı?" diye sorulur. Aktarılırsa hedefe de hassas işaretiyle yazılır; Android önizlemesinde ve Windows pano geçmişinde görünmez. İşaretsiz parolanın ayırt edilemediği kılavuzda yazılır.
5. **İçerik iz bırakmaz.** Metin günlüğe, hata iletisine, tercihlere ve dışa aktarılan günlüğe yazılmaz; ekranda önizlemesi gösterilmez, yalnız karakter sayısı yazılır. Günlükte yön, kumanda adı ve uzunluk bulunur. Uygulama geçmiş tutmaz.
6. **Açma/kapama yönetilen cihazdadır.** Ayarlar → erişim bölümünde **Pano paylaşımı** anahtarı; varsayılan **açık**. Kapalıyken ajan iki yönü de reddeder. Yalnız cihazın kendisinde değişir. Varsayılan açık, çünkü eşleşmiş kumanda zaten ekranı görebiliyor ve metin yazabiliyor; yine de okuma yeni bir yoldur ve kapatılabilir.
7. **Yer.** Genel bakış'ta **Pano** kutusu (iki düğme) ve uzak ekran araç çubuğunda aynı iki eylem. Ayrı sayfa ve menü satırı yoktur: gösterilecek liste yok.
8. **Protokol.** `clipboard.get` ve `clipboard.set`; yetenekler `clipboard.read` ve `clipboard.write`. Android ajanı `clipboard.read` için `unsupported` bildirir. Protokol sürümü artmaz: eski ajan yetenekleri bildirmez, kutu görünmez.
9. **Yalnız eşleşmiş kumanda** kullanır; aktarım var olan TLS bağlantısından geçer, bulut kullanılmaz.

## Değerlendirilen Alternatifler
- **Kendiliğinden eşitleme:** en rahatı. Telefon → PC yönü uygulama kapalıyken Android'de çalışamaz; açıkken de her okumada sistem uyarısı çıkabilir. PC yönünde kopyalanan her parola telefona giderdi.
- **PC ↔ PC'de isteğe bağlı eşitleme:** teknik olarak mümkün; pano izleme, döngü önleme ve daha geniş gizlilik kararı ister. Sonraki adıma bırakılır.
- **Erişilebilirlik servisi ya da kendi klavyemizle arka planda okumak:** kısıtı dolanmak olur; klavye değiştirmek orantısız.
- **Android paylaşım menüsü ve metin seçme menüsü ("PC'ye gönder"):** uygulamayı açmadan gönderir, izinlidir; cihaz seçimi ve kapalı bağlantı akışı ister. İyi bir sonraki adım.
- **Resim aktarımı:** boyutu mesaj sınırını aşar, dosya kanalı ve biçim dönüşümü ister; bugün Dosyalar ile yapılabiliyor.
- **Metni klavye gibi yazmak (`input` `text`):** ekran yayını gerektirir, uzun metinde yavaş, panoyu doldurmaz.

## Sonuçlar
- Olumlu: bağlantı, kod ve adres gibi metinler iki dokunuşla geçer; pano hiçbir zaman kullanıcı istemeden okunmaz.
- Olumsuz / maliyet: aktarım kendiliğinden değildir. PC'den telefonun panosu alınamaz. Flutter'ın pano arayüzü hassas işaretini bilmediği için Android'de Kotlin, masaüstünde C++ kanalı gerekir.
- Kabul edilen risk: Windows'ta geçmiş (Win+V) ve bulut pano açıksa işaretsiz metin orada kalır; bu, PC'de elle kopyalamakla aynıdır.
- Etkilenen projeler: `windows-agent`, `mobile-app`, `desktop-app`, `protocol`, `packages/rc_core`, `packages/rc_ui`.
