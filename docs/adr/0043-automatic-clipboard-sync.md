# ADR-0043: Panonun kendiliğinden eşitlenmesi

- **Durum:** Kabul (kullanıcının isteği); ayrıntılar öneri
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı (eşitleme kendiliğinden, varsayılan açık, Gönder ve Al yok; "Bilgisayara gönder": "menüyü de ekle", 2026-12-22); 3–9. maddelerdeki ayrıntılar öneridir
- **Yerine geçtiği:** ADR-0038'in 1, 2, 4 (soru sorma) ve 7. maddeleri; o belgenin geri kalanı geçerlidir

## Bağlam
Kullanıcı 1.4.0'ı kurduktan sonra: "Pano kısmında gönder ve al olmasın. Pano özelliğini aç olsun ve bundan sonra bilgisayarda ne kopyalarsam telefona da kopyalansın, telefonda ne kopyalarsam bilgisayara gelsin. Bu otomatik olsun, aynı Windows telefon kontrolü gibi."

**Android kısıtı değişmedi.** Android 10'dan beri panoyu yalnız odaktaki uygulama ve varsayılan klavye okuyabilir ([gizlilik değişiklikleri](https://developer.android.com/about/versions/10/privacy/changes)). Erişilebilirlik ve ön plan hizmetleri istisna olarak geçmez; Android'in kaynak kodundaki `ClipboardService` denetiminde de yoktur. Değişiklik haberi de yalnız okuyabilen uygulamaya gelir. Odak olmadan **yazmak** yasak değildir. Samsung'un davranışı belgelerden doğrulanamadı.

## Karar
1. **Kendiliğinden, iki yönlü, varsayılan açık.** Gönder ve Al düğmeleri ile ekran üst çubuğundaki Pano menüsü kalkar. Pano kutusunda her cihaz için bir anahtar ve son aktarımın sonucu durur.
2. **Yönler:**

   | Kopyalanan yer | Ne zaman gider |
   |---|---|
   | PC → telefon | Hemen; telefondaki uygulama arka planda olsa da (gerçek telefonda denenecek) |
   | Telefon → PC | Uygulama öndeyken hemen; başka uygulamada kopyalandıysa Remote Control öne gelince |
   | PC → PC | Hemen |

3. **İçerik haberle gelmez.** Ajan `clipboard.watch` diyen bağlantılara yalnız kopyalama kimliği yollar (`clipboard.changed`); kumanda metni `clipboard.get` ile ister. Masaüstü uygulaması kendi PC'sindeki kopyalamayı yerel yönetim kanalından öğrenir ve bağlı cihazlara `clipboard.set` ile yazar. Panoyu PC'de `rc-session` dinler (`AddClipboardFormatListener`).
4. **Döngü yok.** Aldığımız metin panoya işaretli yazılır (Windows'ta `RemoteControlClipboard` biçimi, Android'de `RemoteControl` etiketi) ve yeni kopyalama sayılmaz.
5. **Bağlanınca** iki taraftan hangisinde daha son kopyalandıysa o aktarılır; 5 dakikadan eski metin aktarılmaz, dünkü kopya bugünkünü ezmez.
6. **Gizli işaretli içerik hiç aktarılmaz**, sorulmaz da. İşaret koymayan programdan kopyalanan parola ayırt edilemez ve aktarılır; bu, eşitlemenin bedelidir ve kılavuzda yazar.
7. **Bağlantı açık tutulur.** Eşitlenen cihazlara sayfaları açılmadan bağlanılır. PC'de pencere kapanınca uygulama saat yanında kalır. Telefon arka plandayken kopan bağlantı yeniden denenmez (pil); öne gelince hemen denenir. Bu sırada PC'de kopyalanan metin, PC'deki uygulama telefona kendi bağlantısından yazabiliyorsa yine gelir.
8. **"Pano paylaşımı"** (yönetilen cihazdaki izin, ADR-0038 §6) aynen durur ve iki yönü de keser. Sınır 128 KiB düz metindir; metin günlüğe yazılmaz ve ekranda gösterilmez.
9. **"Bilgisayara gönder".** Android'in metin seçme (`ACTION_PROCESS_TEXT`) ve paylaşma (`ACTION_SEND`, düz metin) menülerinde görünür; Remote Control'ü elle açmadan gönderir. Öbür uygulamanın üstünde küçük bir pencere açılır.
   - Tek PC eşleşmişse metin hemen gider, birden çoksa hangisi olduğu sorulur. Bağlantı o iş için kurulur ve kapanır; hata nedeniyle yazılır, yeniden denenebilir.
   - Pano eşitlemesi o PC ile kapalı olsa da çalışır: kullanıcı gönderimi kendisi istemiştir. PC'deki "Pano paylaşımı" izni kapalıysa gönderilmez.
   - 128 KiB sınırı geçerlidir; metin ekranda gösterilmez ve günlüğe yazılmaz. Android bu menülerde gizli işareti vermez; seçilen parola da gider.
   - Pencere menülerde görünebilmek için dışa açıktır: telefondaki başka bir uygulama da onu metinle açabilir. Pencere kullanıcıya görünür ve yalnız PC'nin panosuna yazar; aynı uygulama telefonun panosuna yazarak da eşitlemeyle aynı sonucu alabilirdi.

## Değerlendirilen Alternatifler
- **Erişilebilirlik hizmetiyle arka planda okumak:** belgelerde ve Android kaynağında dayanağı yok; yapılmadı.
- **Kendi klavyemiz:** arka planda okuyabilir; kullanıcının klavyesini değiştirmek orantısız.
- **Metni olayla birlikte yollamak:** bir tur kazandırır; ama kullanmayacak bağlantılara da içerik giderdi.

## Sonuçlar
- Olumlu: PC'de kopyalanan metin telefonda hazırdır; düğme yoktur.
- Olumsuz: telefon → PC yönü telefonda uygulamayı öne getirmeyi ya da "Bilgisayara gönder"i gerektirir. Kopyalanan her düz metin eşleşmiş cihazlara gider. Sürekli bağlantı telefonun pilini bir miktar etkiler (ölçülmedi).
- Android 12+ uygulama metni okurken "panonuzdan yapıştırdı" iletisi gösterebilir. Yeni kopyalama yoksa metin okunmaz.
- Etkilenen projeler: hepsi.
