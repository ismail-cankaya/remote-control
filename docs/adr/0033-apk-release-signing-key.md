# ADR-0033: APK sürüm imzası — kendi anahtar, repo dışında

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-21
- **Karar veren:** Kullanıcı

## Bağlam
[ADR-0015](0015-no-paid-code-signing.md) APK'nın kullanıcının kendi anahtarıyla imzalanmasını öngörüyor. Bugün `mobile-app/android/app/build.gradle.kts` sürüm (release) derlemesini de hata ayıklama anahtarıyla imzalıyor (Flutter şablonundaki `TODO`). Hata ayıklama anahtarı her makinede farklı ve geçicidir; Android aynı paketi yalnız aynı anahtarla güncellemeye izin verdiği için kalıcı bir sürüm anahtarı gerekir. Uygulama Play Store'a konmaz, APK olarak elle kurulur.

## Karar
1. **Anahtar:** bir kez, kullanıcının kendisi tarafından `keytool` ile üretilir (Android Studio'nun `jbr\bin\keytool.exe`'si; PATH'te değil): RSA 4096, geçerlilik 10 000 gün, takma ad `rc-release`. Şifreleri kullanıcı girer; asistan şifreleri görmez ve yazmaz.
2. **Saklama:** anahtar deposu repo dışında, `%USERPROFILE%\.rc-keys\rc-release.jks`. Gradle ayarları `mobile-app/android/key.properties` dosyasında (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`); dosya `.gitignore`'a eklenir. Repoda yalnız şablonu `key.properties.example` durur.
3. **Derleme:** `release` derlemesi `key.properties` varsa sürüm anahtarıyla imzalanır; yoksa derleme **anlaşılır bir hatayla durur** (sessizce hata ayıklama anahtarına düşmez). `debug` derlemeleri değişmez.
4. **Yedek:** kullanıcı `.jks` dosyasını ve şifreleri ayrı bir yere (parola yöneticisi + harici disk) yedekler. Anahtar kaybolursa uygulama ancak kaldırılıp yeniden kurulabilir: telefondaki ajan kimliği ve eşleşmeler kaybolur, PC'lerle yeniden eşleştirmek gerekir.
5. **Geçiş:** telefondaki mevcut (hata ayıklama imzalı) kurulumun üstüne sürüm APK'sı kurulamaz; bir kez kaldırıp kurmak ve eşleştirmeyi yenilemek gerekir. Kılavuzda anlatılır.
6. **Dağıtım biçimi:** tek evrensel APK (`flutter build apk --release`); ABI'ye bölmek gerekmiyor.

7. **Küçültme (uygulamada eklendi, 2026-12-21):** release derlemesinde R8 küçültmesi kapalı. Ajan çekirdeğindeki Ktor/Netty isteğe bağlı sınıflara (HTTP/3, tcnative) başvurduğu için R8 derlemeyi durduruyor; yansıma ve JNI kullanan bu kütüphaneler ile WebRTC için kural yazmak çalışma anında kırılma riski taşıyor. Bedeli daha büyük APK (~132 MB evrensel).

## Değerlendirilen Alternatifler
- **Hata ayıklama anahtarıyla devam:** makine değişince ya da anahtar silinince güncelleme kırılır; "imzalı APK" kabul ölçütünü karşılamaz.
- **Şifrelenmiş anahtar deposunu repoya koymak:** yedek kolaylaşır, ama sızma riski ve depo herkese açılırsa saldırı yüzeyi; kişisel proje için repo dışı + yedek yeterli.
- **Play App Signing:** Play Store'a yükleme gerektirir; proje Play'e çıkmıyor.

## Sonuçlar
- Olumlu: kararlı imza; güncellemeler veriyi koruyarak üstüne kurulur; sır git'e girmez.
- Olumsuz / maliyet: anahtarın yedeği kullanıcının sorumluluğunda; mevcut telefonda bir kez kaldır-kur ve yeniden eşleştirme.
- Etkilenen projeler: `mobile-app` (Gradle imza ayarı, `.gitignore`, şablon), `docs/` (kılavuz: anahtar üretimi ve yedek).
