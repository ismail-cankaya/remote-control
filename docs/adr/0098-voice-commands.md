# ADR-0098: Sesli komut

- **Durum:** Kabul
- **Tarih:** 2026-12-25
- **Karar veren:** Kullanıcı ("bilgisayarı kilitle" dersin, telefon yapar); ayrıntılar öneri

## Bağlam
Sık yapılan işler (kilitleme, ses, medya, uygulama açma) için telefonda birkaç dokunuş gerekiyor. Bunların söylenerek yapılması isteniyor.

## Karar
1. **Düğmeyle başlar.** Telefonda Cihazlar'da ve cihaz sayfasında mikrofon düğmesi vardır. Uygulama sürekli dinlemez, "uyandırma sözü" yoktur; bir cümle bitince, pencere kapanınca ya da uygulama arkaya geçince mikrofon kapanır.
2. **Tanıma Android'indir** (`SpeechRecognizer`). Telefonda çalışan tanıma varsa (Android 12+) önce o; dili bilmiyorsa ya da yoksa telefonun varsayılan konuşma hizmeti kullanılır. Kendi modelimiz ve yeni bağımlılık yoktur. İzin (mikrofon) ilk kullanımda sorulur.
3. **Anlama bizimdir, sabit kurallıdır** (`parseVoice`, `rc_ui`). Türkçe ve İngilizce birlikte tanınır. Sözcükler tam eşleşir: "kilitleme" ya da "don't lock" komut sayılmaz; "ışığı kapat" bilgisayarı kapatmaz. Anlaşılmayan cümle hiçbir şey yapmaz.
4. **Hangi cihaz:** adı söylenen → açık olan → son kullanılan → tek uygun olan; belli değilse sorulur. "Bilgisayarı" ve "telefonu" yalnız o türdeki cihazları seçer. Sonuç her zaman cihazın adıyla gösterilir. Misafir olunan cihazlara (ADR-0097) komut verilmez.
5. **Kapatma, yeniden başlatma, uyku, hazırda bekletme ve oturumu kapatma dokunarak onaylanır.** Kapatma ve yeniden başlatma 30 saniye bekler, "kapatmayı iptal et" denebilir. Ötekiler hemen yapılır.
6. **Yeni yetki yoktur.** Komutlar düğmelerin kullandığı metotlarla gider; sıkı mod, izinler ve denetim günlüğü aynen geçerlidir. Protokol değişmez.

## Değerlendirilen Alternatifler
- **Yapay zekâ ile anlama:** daha serbest cümle, ama yanlış anlaşılan bir "kapat" iş kaybettirir; ayrıca sunucu ya da büyük bir model ister.
- **Google Assistant / Gemini bağlantısı:** Türkçe'de özel eylem desteği güvenilir değil, uygulamanın mağazada olmasını ister.
- **Sesle onay:** çevredeki ses de onaylayabilir.

## Sonuçlar
- Olumlu: iki dilde, ek kurulum olmadan; yanlış anlamada zarar sınırlı.
- Olumsuz: yalnız bilinen kalıplar tanınır. Telefonda çalışan tanıma yoksa ses, telefonun konuşma hizmetine (çoğunlukla Google) gider; bu, uygulamanın kendisinin gönderdiği bir şey değildir ama kılavuzda yazılır.
- Masaüstü uygulamasında sesli komut yoktur.
- Etkilenen projeler: `mobile-app`, `rc_ui`.
