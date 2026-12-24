# ADR-0041: Telefonu Bluetooth klavye, fare ve oyun kolu olarak kullanma

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-22
- **Karar veren:** Kullanıcı

## Bağlam
Kullanıcı Bluetooth eklemek istedi ve iki yolun da planlanmasını istedi ("İkisini de planla"). Bu ADR birinci yoldur: telefon, PC'ye sıradan bir Bluetooth klavye, fare ve kol gibi görünür. İkinci yol, uygulamanın bağlantısının Bluetooth'tan yürümesi, [ADR-0042](0042-bluetooth-transport.md)'dedir.

Android bunun için [`BluetoothHidDevice`](https://developer.android.com/reference/android/bluetooth/BluetoothHidDevice) arayüzünü sunar (Android 9, API 28; uygulamamız zaten en az 29 ister). PC'de ajan, ağ, sürücü ya da VIIPER gerekmez. Araştırmada çıkan sınırlar:

- **Her telefonda yok.** Bazı üreticiler profili kapatıyor ([Kontroller](https://github.com/raghavk92/Kontroller): "Many device manufacturers have disabled the Bluetooth HID device profile"). [Fairphone 6](https://forum.fairphone.com/t/bluetoothhiddevice-profile-not-exposed-on-fairphone-6/132462) için bildirim var; [JoyCon Droid](https://joycon.gitbook.io/joycondroid/compatibility) OnePlus, Motorola, Huawei, LG, Sony ve Xiaomi'yi sayıyor. Bunlar topluluk bilgisidir, resmî liste bulunamadı. Uygulama kapalı profili açamaz.
- **Yalnız uygulama görünürken çalışır.** Belge: "The app will be automatically unregistered if it is not foreground". Android kaynağındaki [değişiklik](https://android.googlesource.com/platform/packages/modules/Bluetooth/+/7437885bd1%5E%21/) sınırı "görünür" önemine koyar; ön plan servisi bunu aşmaz. *(Yanlış çıktı: [ADR-0092](0092-background-bluetooth-input.md).)*
- **Aynı anda tek uygulama.** Kayıt sürerken telefonun kendi Bluetooth klavye, fare ve kol kullanımı (HID Host) kapanır.
- **Kol Xbox kolu sayılmaz.** Kol sıradan HID kolu olarak görünür. XInput yalnız Xbox sınıfı aygıtları okur ([Microsoft](https://github.com/MicrosoftDocs/win32/blob/docs/desktop-src/xinput/xinput-and-directinput.md)). Yalnız XInput okuyan oyunlar kolu görmez. DirectInput ya da ham HID okuyan oyunlar görebilir, Steam Input kolu Xbox koluna çevirebilir; GameInput'ta kolun eşlemesi olması gerekir ([belge](https://learn.microsoft.com/en-us/gaming/gdk/docs/features/common/input/hardware/input-hardware-interfaces)).

## Karar
1. **Klavye ve fare asıl iş, kol ek özelliktir.** Oyunda önerilen yol Faz 13'teki Wi-Fi kolu olarak kalır. Bluetooth kolu sayfasında "Bazı oyunlar bu kolu görmez; Steam'de Steam Input'u açın" yazar.
2. **Yer:** Cihazlar sayfasında ayrı "Bluetooth ile kumanda" girişi. Eşleşmiş ajan istemez; PC dışındaki aygıtlarla (TV, tablet) da çalışabilir ama yalnız Windows sınanır. Sekmeler: Fare, Klavye, Kol.
3. **Tek HID tanımı:** klavye, fare ve kol aynı tanımda ayrı rapor kimlikleriyle bildirilir. Bilgisayar tanımı saklayabileceği için sekmeye göre değişen tanım yeniden eşleme gerektirebilirdi. Bedeli: kol, kullanılmasa da PC'de bağlı görünür.
4. **Klavye tuş gönderir, harf değil.** HID'de harfi PC'nin klavye düzeni belirler. Kullanıcı düzeni bir kez seçer: Türkçe Q (varsayılan) ya da İngilizce (ABD). O düzende olmayan karakter (emoji gibi) gönderilmez, kullanıcıya söylenir. Bugünkü ağ üzerinden Unicode yazma değişmez.
5. **Kol** mevcut yüzeyi, profilleri ve kişisel düzenleri (`rc_ui/gamepad`) kullanır; yalnız gönderici değişir. Titreşim ilk sürümde yok.
6. **Eşleme** işletim sistemininkidir: telefon kısa süre görünür yapılır, PC'nin Bluetooth ayarından eklenir. Telefon PC'ye önceden bağlıysa eski eşlemeyi iki tarafta silmek gerekebilir (Kontroller bunu bir kez ister); sayfa adımları anlatır.
7. **Güvenlik:** uygulama yalnız kullanıcının listeden seçtiği, eşlenmiş bilgisayara bağlanır; kendiliğinden bağlanmaz. Giriş şifrelemesi Bluetooth'undur. Ajan arada olmadığı için uygulamanın izinleri, eşleşmiş cihaz listesi ve ekrandaki göstergesi **uygulanmaz**; erişimi kaldırmak için eşleme Windows'tan silinir. Gerçek klavye gibi davrandığından kilit ekranında ve yönetici onayında da yazabilmesi beklenir. Yazılanlar günlüğe geçmez.
8. **Bırakma:** sayfa kapanınca, uygulama arka plana geçince ya da bağlantı kesilirken önce boş rapor (bütün tuşlar bırakılmış) gönderilir. Dönüşte kayıt yenilenir. Bağlantı aniden koparsa Windows'un basılı tuşu bırakması sınanır.
9. **İzin:** Android 12+ için `BLUETOOTH_CONNECT` ve görünür olmak için `BLUETOOTH_ADVERTISE`, yalnız sayfa ilk açılınca istenir; Android 10–11'de `BLUETOOTH` ve `BLUETOOTH_ADMIN`. Konum ve tarama izni istenmez.
10. **Profil yoksa** sayfa bunu açıkça söyler ve Wi-Fi yolunu gösterir. Yeni paket eklenmez; Kotlin'de yazılır.

## Değerlendirilen Alternatifler
- **BLE üzerinden HID (HOGP):** kapalı profile takılmayabilir ama uygulamanın kendi GATT sunucusuyla HID sunması Android'de desteklenen bir yol olarak bulunmadı. Birinci yol kullanıcının telefonunda çalışmazsa ayrıca araştırılır.
- **Xbox kolunu taklit etmek:** başka üreticinin kimliğini kullanmak gerekir, Windows'un böyle bir kolu kabul edeceği de belirsiz. Reddedildi.
- **PC'de ajanla Xbox koluna çevirmek:** yine sürücü ister; Faz 13 bunu Wi-Fi'da yapıyor.
- **Hazır uygulama kullanmak:** deneme için uygun, ama kişisel düzenlerimizi kullanamaz.

## Sonuçlar
- **Olumlu:** ağsız ve ajansız çalışır; ajanın kurulu olmadığı PC'de bile klavye ve fare olur.
- **Olumsuz:** telefona bağlıdır; ekran kapalıyken çalışmaz; bazı oyunlar kolu görmez; ajanın izin denetimi yoktur.
- **Risk:** kullanıcının telefonunda profil kapalı olabilir. Bu yüzden Faz 14'ün ilk işi küçük bir denemedir, sonuç olumsuzsa faz durur.
- **Etkilenen projeler:** `mobile-app`, `packages/rc_ui`. Ajanlar ve protokol değişmez.

## Uygulama notu (2026-12-22)
- §7 "kendiliğinden bağlanmaz": uygulama arka plandan dönünce, kullanıcının o oturumda zaten seçtiği bilgisayara yeniden bağlanır. Sayfa yeniden açılınca bağlanmaz, son bilgisayar için tek dokunuşluk düğme gösterilir.
- Bağlantıyı bilgisayar başlatırsa: son seçilen bilgisayarsa kabul edilir, değilse kullanıcıya sorulur ve yanıta kadar girdi gönderilmez.

## Uygulama notu (2026-12-23, 1.14.3)
Samsung SM-A346E (Android 16) ve Windows 11 ile sınandı:
- Telefon HID hizmetini yalnız kayıt sürerken, yani sayfa açık ve uygulama görünürken duyurur (Windows'tan SDP sorgusu: sayfa kapalı 0 kayıt, açık 1 kayıt).
- Windows hizmetleri eşleme sırasında kaydeder. Eşleme telefonun Bluetooth ayarından, uygulama görünmezken yapılınca HID (`1124`) kaydedilmez; sonraki her bağlantıda Windows HID kanalını reddeder (L2CAP sonucu 0x2). §6'daki "gerekebilir" bu durumda kesindir.
- Android uygulamaya nedeni söylemez. Uygulama telsiz bağlantısının kurulduğunu (`ACTION_ACL_CONNECTED`) izler: kurulduğu hâlde klavye kanalı açılmadıysa eşlemenin yenilenmesini ister (`HidNotice.refused`). Bu bir çıkarımdır; bağlantı uygulama açılmadan önce kurulmuşsa genel ileti yazılır.
- Eşleme sırasında ekran kapanırsa kayıt silineceği için sayfa açıkken ekran açık tutulur.
- Eşleme sayfa açıkken yenilenince Windows telefonu klavye, fare ve oyun denetleyicisi olarak kurdu ve bağlandı. Denenen: imleç, sol ve sağ tık, Türkçe Q harfleri (`ğüşöçıİĞ`), `@#₺[/?'`, silme, Enter, Ctrl birleşimi; kolun bütün düğme, tetik, yön ve çubukları (`joyGetPosEx`). Düğme basılıyken arka plana geçince bırakıldı, dönünce 3 saniyede kendiliğinden bağlandı.
- Denenmedi: oyun içinde kol ve Steam Input, kaydırma, kilit ekranında yazma, ani kopma, uzun süreli pil ve gecikme.
