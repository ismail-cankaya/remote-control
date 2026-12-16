# ADR-0026: Android dosya sistemine erişim kapsamı

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-16
- **Karar veren:** Kullanıcı (2026-12-16; silme: yalnız kalıcı silme, önerilen seçenek)

## Bağlam
Kabul ölçütü "Dosyalar (tüm dosyalara erişim): gezinme, indir, yükle, sil, yeniden adlandır, klasör oluştur". Faz 3'teki `fs.*` ve `/files` protokolü ([ADR-0022](0022-file-transfer-protocol.md)) platformdan bağımsız tasarlandı (`separator`). Android'e özgü durumlar:
- Paylaşılan depolamanın tamamı için Android 11+ `MANAGE_EXTERNAL_STORAGE` ("Tüm dosyalara erişim", Ayarlar'dan kullanıcı verir) gerekir; Android 10'da `requestLegacyExternalStorage` + depolama izni.
- `/data`, başka uygulamaların `Android/data` / `Android/obb` klasörleri Android 11+ zaten erişilemez.
- Android'de genel bir **Geri Dönüşüm Kutusu yok**. MediaStore çöp kutusu (API 30+) yalnız medya dosyaları içindir ve her istekte telefonda kullanıcı onayı penceresi açar — uzaktan kullanılamaz.
- Galeri ve diğer uygulamalar dosyaları MediaStore'dan görür; doğrudan dosya yazınca/silince tarama yapılmazsa galeride görünmez veya hayalet kalır.

## Karar
1. **İzin:** `MANAGE_EXTERNAL_STORAGE` (Android 11+), Android 10'da `READ/WRITE_EXTERNAL_STORAGE` + `requestLegacyExternalStorage`. İzin yoksa `fs.read`/`fs.write` yetenekleri `no_permission` ([ADR-0025](0025-android-control-actions.md)).
2. **Kökler (`fs.roots`, `separator: "/"`):** `drive` türünde "Dahili depolama" (`/storage/emulated/0`) ve takılı her SD kart/USB bellek (`StorageManager.storageVolumes`), `totalBytes`/`freeBytes` ile; bilinen klasörler `downloads`, `documents` ve yeni tür `pictures` (`DCIM`). Tanınmayan türü eski kumanda "diğer" sayar.
3. **Yasak yollar:** uygulamanın kendi özel ve harici klasörleri (`/data/data/io.rcontrol.mobile`, `…/Android/data/io.rcontrol.mobile`) — her işlem `permission_denied`. Sembolik bağlar çözüldükten sonra denetlenir; kalıcı silme bağların içine inmez (Faz 3 ile aynı kural, `agent-core`'da ortak).
4. **Silme:** `fs.recycle` yeteneği `unsupported`. `fs.delete {permanent: false}` → bütün istek `unavailable` (`data.reason: "no_recycle"`). Kumanda `fs.recycle` yoksa doğrudan "Kalıcı olarak silinecek" onayını gösterir (iki adımlı onay Faz 3'teki gibi).
5. **Gizli ve salt okunur:** adı `.` ile başlayan girdiler gizli; `readOnly` = yazılamaz. Faz 3'teki yol kuralları (`..`, boş bileşen, NUL, 1 MiB yanıt sınırı, 10 000 girdi) aynen; Windows'a özgü olanlar (sürücü harfi, ADS, sondaki nokta) Android'de uygulanmaz.
6. **Medya taraması:** yükleme tamamlanınca, yeniden adlandırma ve silmeden sonra etkilenen yollar `MediaScannerConnection.scanFile` ile taranır.
7. **Aktarım:** `/files` uçları Faz 3 protokolüyle birebir (`Range`/`If-Range`/`ETag`, `.rcpart` + `HEAD` ile devam, 409 çakışma, kumanda başına 4 aktarım); yarım yüklemelerin dizini uygulamanın özel klasöründe; büyük aktarım sürerken CPU wake lock tutulur (ADR-0014).

## Değerlendirilen Alternatifler
- **Uygulamaya ait çöp klasörü** (`/storage/emulated/0/.RemoteControlTrash`, 30 gün sonra otomatik silinir; `fs.recycle` `available`): yanlışlıkla silinen dosya kurtarılabilir; ama dosyalar galeri ve diğer uygulamalarda "silinmiş" görünüp yer kaplamaya devam eder, kurtarma için ayrı bir arayüz gerekir. Kullanıcı tercih ederse bu seçilir.
- **MediaStore çöp kutusu:** yalnız medya; her silmede telefonda onay penceresi — uzaktan kullanımla bağdaşmaz.
- **SAF (Storage Access Framework) ile klasör izni:** kullanıcı her kök için klasör seçer; tam erişim yerine sınırlı ve yavaş (`DocumentFile`), `Range` ve yeniden adlandırma zahmetli.

## Sonuçlar
- Olumlu: Faz 3 protokolü değişmeden telefonda da çalışır; kumandadaki Dosyalar sekmesi ve aktarım listesi aynen kullanılır.
- Olumsuz / maliyet: telefonda silinen dosya geri alınamaz (iki adımlı onay ile hafifletilir); "Tüm dosyalara erişim" Play Store politikası açısından kısıtlı (dağıtım Play dışı, ADR-0015).
- Etkilenen projeler: `mobile-app` (`agent-core` `fs` ve aktarım, izinler), `packages/rc_ui` (`fs.recycle` yokken doğrudan kalıcı silme onayı; `pictures` kök simgesi), `protocol` (yeni kök türü, `no_recycle` nedeni).
