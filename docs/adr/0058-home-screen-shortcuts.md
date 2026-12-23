# ADR-0058: Ana ekran kısayolları

- **Durum:** Önerildi (sürümü yapılırken kesinleşir)
- **Tarih:** 2026-12-23
- **Karar veren:** Kullanıcı (özellik); ayrıntılar öneridir

## Bağlam
Bilgisayarı kilitlemek ya da sesini kapatmak için uygulamayı açıp cihaza girmek gerekiyor. Kullanıcı bunları widget ve hızlı ayar düğmesiyle istedi.

## Karar
1. **Kısayol yalnız sabit üç iş yapar:** kilitle, sesi aç/kapat, fare ekranını aç. Kapatma ve yeniden başlatma yoktur.
2. **İsteği Kotlin gönderir,** Flutter başlatılmaz: bağlanır, `hello`, tek istek, kapanır; en çok 8 saniye.
3. **Kimlik** kullanıcı kısayola bilgisayar seçince saklanır (Keystore ile mühürlü, uyarı servisiyle aynı yöntem) ve eşleşme silinince silinir. Parmak izi her bağlantıda denetlenir.
4. **Telefon kilitliyken** iş yapılmadan önce kilit açtırılır.
5. Ağ yoksa Bluetooth köprüsü denenir (ADR-0042).

## Değerlendirilen Alternatifler
- **Uygulamayı arka planda açıp isteği oradan göndermek:** birkaç saniye sürer ve Android arka plandan ekran açtırmaz.
- **Sürekli açık bağlantı:** pil harcar; tek istek için gereksizdir.

## Sonuçlar
- Olumlu: ajan ve protokol değişmez, 1.x bilgisayarlarla çalışır.
- Olumsuz: kimliğin ikinci bir kopyası tutulur; ses düğmesi açık/kapalı durumunu ancak dokununca öğrenir.
- Etkilenen projeler: `mobile-app`, `agent-core`, `rc_ui`.
