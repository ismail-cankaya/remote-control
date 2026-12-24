# 5.6.1 devir notu

5.6.1'i sürdürecek oturum içindir. Sürüm bitince içindekiler `docs/phases/` sürüm bölümüne ve ADR-0070'e taşınır, bu dosya silinir.

- **Dal:** `feature/5.6.1-shared-account-limits` (`main` f87ff57 üstünden)
- **Durum:** servis bitti, uygulama ekranı yazıldı; Android bildirimi, belgeler ve sürüm numarası duruyor. `release/5`'e girmedi, sürüm hâlâ 5.5.0+86.

## Ne yapıyor

Ortak hesapta (ebeveynin kendi yönetici hesabı) süre dolunca ekran kararır ve parola sorar. Doğru parolada seçenekler: 30 dakika, 1 saat, bugün serbest, ben kullanıyorum. Kapatma ve hesap değiştirme her zaman açıktır. Parola ayrı bir ebeveyn parolasıdır; konmamışsa Windows yönetici parolasıdır.

## Biten

| Bölüm | Dosyalar |
|---|---|
| Sınır motoru, ebeveyn parolası | `windows-agent/internal/balance/parent.go`, `internal/authz` |
| Kararan ekran ve parola kutusu | `windows-agent/internal/helper/shade*`, `internal/shade` |
| İstekler, Yönetici Modu, denetim, uyarı | `windows-agent/internal/server/balance.go`, `elevation.go`, `alerts.go`; `protocol/README.md` §5.18 |
| Dart istemcisi | `packages/rc_core/lib/src/client/balance.dart`, `elevation.dart` |
| Ortak hesap anahtarı, "önce ortak hesap yap" açıklaması, ortak hesapta yalnız uyar/karart | `packages/rc_ui/lib/src/screens/balance/balance_page.dart` |
| Ebeveyn parolası koy, değiştir, kaldır, unuttum | `packages/rc_ui/lib/src/screens/balance/parent_password.dart` |
| Yönetici Modu penceresinde ebeveyn parolası | `packages/rc_ui/lib/src/screen/elevation_dialog.dart`, `widgets/admin_mode.dart` |

## Kalan

1. **Android bildirimi (Kotlin), başlanmadı.** Servis `{kind:"parent", what:"reset"|"closed", account}` gönderiyor, Dart ayarında türü var.
   - `mobile-app/android/agent-core/src/main/kotlin/io/rcontrol/agent/alerts/PcAlerts.kt`: `PcAlert`'e `what: String = ""`.
   - `mobile-app/android/app/src/main/kotlin/io/rcontrol/mobile/alerts/PcAlertService.kt`: `"parent"` dalı; dokununca dijital denge açılır. `PcAlertsChannel.kt` içindeki tür listesine de bakılmalı.
   - `mobile-app/android/app/src/main/res/values/strings.xml`: iki metin. Test: agent-core `PcAlertsTest.kt`.
2. `protocol/README.md` §5.18 hata tablosunda `blank_password` satırı eksik (maddelerde geçiyor).
3. ADR-0070 ve `docs/adr/README.md` satırı. ADR-0063 ayrı yönetici parolasını reddetmişti; buradaki yalnız dijital denge ve ortak hesap içindir, farkı yazılmalı.
4. Sürüm bölümü ("Sonuç", "Elle denenecekler"), `docs/README.md`, `docs/user-guide.md`, projelerin `docs/code-overview.md` dosyaları ve değişiklik geçmişleri.
5. Sürüm 5.6.1+87: `desktop-app/pubspec.yaml`, `mobile-app/pubspec.yaml`, `packages/rc_ui/lib/src/version.dart`, `windows-agent/internal/version/version.go`. `TestVersionMatchesApps` eşitliği denetler.
6. Bütün testler, sonra `main`'i alıp `release/5`'e `--no-ff` birleştirme. `test` ve `main` kullanıcının onayını ister.

## Sonraki sürümler

Her biri kendi `feature/<sürüm>-<ad>` dalında ve bir sonraki ADR numarasıyla (0071'den başlar): 5.6.2 "şimdi çocuk kullanıyor", 5.6.3 her güne ayrı süre, 5.6.4 çocuk profilleri, 5.6.5 çocuk ekranı, 5.6.6 koruma rehberi, 5.6.7 telefondan ara ver ve süre ver, 5.6.8 izinli uygulamalar, 5.6.9 yeni uygulama onayı, 5.6.10 uygulama türleri, 5.6.11 ödev modu, 5.6.12 haftalık özet, 5.6.13 molalar, 5.6.14 kazanılan süre, 5.6.15 birden çok bilgisayar. Yaşa bağlı değerler değiştirilebilir hazır ayardır. 5.6.16 telefonun çocuk modudur ve kullanıcının Samsung Kids denemesini bekler, ondan önce başlanmaz.

## Kararlar (ADR-0070'e yazılacak)

Kullanıcının kararları: süre dolunca ekran kararır ve parola ister; ayrı parola konabilir, konmazsa yönetici parolası geçer. Aşağıdakiler öneri olarak uygulandı:

- Ortak hesap açılırken parola bir kez sorulur; doğrulanmadan sınır kaydedilmez. Aynı parola Yönetici Modu'nu da açar.
- Ortak hesapta kilit ve uyku yoktur; eski kurallar karartmaya döner. Sebep: hesabın Windows parolasını bilen kilidi zaten açar.
- İlk ebeveyn parolası Windows yönetici parolasıyla konur; değiştirme ve kaldırma şu anki ebeveyn parolasını ister. Unutulursa Windows yönetici parolasıyla sıfırlanır, telefona uyarı gider, denetim günlüğüne yazılır. İstenirse sıfırlama yalnız eşleşmiş telefondan yapılır (`resetRemote`).
- Parolasız Windows hesabında önce ebeveyn parolası konur (`blank_password`); ilk parola bu durumda açık Yönetici Modu ile kabul edilir.
- Beş yanlış denemede ekran 5 dakika bekler. Telefonun Yönetici Modu bundan etkilenmez, sayaçlar ayrıdır.
- "Ben kullanıyorum" 30 dakika dokunulmayınca biter. Verilen süre bilgisayarın bütününe ait kuralların hepsini kapsar.
- Ekranı açan tek bir Windows hesabı vardır. Onun parolası sonradan boşalırsa ekran "yanlış" der; Windows parolası yeniden konur ya da telefondan açılır.
- Karartma penceresi kapatılırsa birkaç saniyede geri gelir ve telefona bildirilir.
- Ortaklık, sınır varken ve başka yönetici yokken kapatılamaz (`no_other_admin`): kullanıcı kendini dışarıda bırakamaz (ADR-0068).
- Uygulamada sessizce çalışmayan satırlar nedenini ve ne yapılacağını yazar.

## Test sonuçları

| Test | Sonuç |
|---|---|
| `go vet` (Windows hedefi) | temiz |
| Linux: `go test -race` balance, shade, authz | geçti |
| Wine: authz, agent, shade | geçti |
| Wine: helper | `TestShadeWindowCoversMonitors` dışında geçti; bu iş başlamadan da kalıyordu |
| Wine: server | `TestProcessListReturnsProcesses` ve `TestCallEndsWithItsConnections` dışında geçti; ikisi önceden de kalıyordu |
| Wine: alerts | koşulmadı |
| rc_core | analiz temiz, 240 geçti, 1 atlandı |
| rc_core interop "dijital denge", Wine altındaki gerçek servisle | geçti |
| rc_ui | analiz temiz; `balance_test.dart` geçiyor. Son tam koşuda yalnız "pc light" ve "phone light" altın görüntüleri kaldı, ikisi önceden de kalıyordu |
| desktop-app, mobile-app | 5.6.1 değişiklikleriyle koşulmadı. Önceki durum: desktop-app'te Windows yolu isteyen 2 test kalıyordu, mobile-app geçiyordu |

Gerçek Windows'ta, telefonda ve kurulum dosyasıyla hiçbir şey denenmedi.

## Bulut ortamı

- Go 1.27.5 (`go.mod`), Flutter 3.50.4 / Dart 3.14.4. İkisi de resmî arşivden. Metin eklenince `packages/rc_ui` içinde `flutter gen-l10n`.
- Windows paketleri Linux'ta Wine 9 ve Xvfb ile koşar (`apt install wine64 xvfb`). Depo dışında bir sarmalayıcı:

  ```sh
  #!/bin/sh
  # winexec.sh; WT = saniye sınırı
  exec env -i PATH=/usr/bin:/bin HOME=/tmp/wh WINEPREFIX=/tmp/wp WINEDEBUG=-all \
    timeout ${WT:-300} xvfb-run -a /usr/lib/wine/wine64 "$@" 2>/dev/null
  ```

  `env -i` gerekir, büyük ortam değişkenleri Wine'ı düşürüyor. Kullanımı (`windows-agent` içinde):

  ```sh
  GOOS=windows go test -exec /yol/winexec.sh ./internal/authz | tr -d '\r'
  ```

- `balance` testleri Linux'ta koşulur; Wine'da `TestLockWithoutHelper`, `TestRulePriority` ve `TestSystemReads` kalır.
- Gerçek servisle interop: `rc-testagent` Windows hedefine derlenir, `GO` değişkenine `go run` yerine onu Wine'da çalıştıran bir betik verilir (ilk iki bağımsız değişkeni atar, `/tmp/…` yollarını `Z:\tmp\…` yapar, yalnız `{` ile başlayan satırları geçirir). Wine UDP rotası seçemediği için `internal/netutil/netutil.go`, `go build -overlay` ile yalnız bu derlemede `127.0.0.1` döndürür.

  ```sh
  GO=/yol/go-wine.sh RC_INTEROP_AGENTS=go dart test --run-skipped -t interop \
    -N "dijital denge" test/interop/interop_test.dart
  ```
