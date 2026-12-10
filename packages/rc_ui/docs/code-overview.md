# rc_ui — Kod Açıklaması

## Özet

- **Ne yapar:** İki kumanda uygulamasının (`desktop-app`, `mobile-app`) paylaştığı arayüz katmanı: ekranlar, tema, Türkçe metinler. İleride platform çiftine göre giriş eşlemeleri de burada olacak ([ADR-0008](../../../docs/adr/0008-shared-dart-packages.md)).
- **Şu anki kapsam (Faz 0):** Material 3 tema, gen-l10n ile Türkçe metinler, boş durumlu `DevicesScreen`.
- **Çalıştırma:**
  ```powershell
  cd packages/rc_ui
  flutter pub get
  flutter gen-l10n   # ARB değişince — üretilen dosyalar commit edilir
  flutter test
  flutter analyze
  ```
- **Klasör yapısı:**
  ```
  lib/rc_ui.dart                    # dışa açık API
  lib/l10n/rc_tr.arb                # Türkçe metinler (tek kaynak)
  lib/src/l10n/                     # flutter gen-l10n çıktısı (elle düzenlenmez, commit edilir)
  lib/src/theme.dart                # buildRcTheme
  lib/src/screens/devices_screen.dart
  l10n.yaml                         # gen-l10n ayarları
  test/devices_screen_test.dart
  ```

## Detaylı

### Material bileşenleri: `package:material_ui`

- Flutter 3.47'den itibaren `package:flutter/material.dart` kullanımdan kalktı; Material bileşenleri ayrı `material_ui` paketine taşındı. Bu projede tüm Material importları `package:material_ui/material_ui.dart` üzerinden yapılır.

### Yerelleştirme (`RcLocalizations`)

- `l10n.yaml`: şablon `lib/l10n/rc_tr.arb`, çıktı `lib/src/l10n/rc_localizations.dart`, sınıf `RcLocalizations`, `nullable-getter: false` (`RcLocalizations.of(context)` null dönmez).
- **Neden üretilen dosyalar commit ediliyor:** `flutter: generate: true` yalnızca *uygulamanın kendi* `pub get`'inde çalışır; uygulamalar bu paketi `path:` bağımlılığı olarak kullandığında paketin l10n'u üretilmez. Bu yüzden ARB değiştiğinde `flutter gen-l10n` çalıştırılır ve `lib/src/l10n/` commit edilir.
- Üretilen kod kullanımdan kalkmış `GlobalMaterialLocalizations`'ı kullandığı için analiz dışında tutulur (`analysis_options.yaml`).
- **Yeni metin eklemek:** `rc_tr.arb`'ye anahtar + `@anahtar` açıklaması ekle → `flutter gen-l10n` → widget'ta `RcLocalizations.of(context).anahtar`. Widget'larda sabit metin yazılmaz.
- Uygulamalar `RcLocalizations.localizationsDelegates` ve `supportedLocales`'i (`[Locale('tr')]`) `MaterialApp`'e verir.

### Tema — `buildRcTheme(Brightness)`

- Material 3, `ColorScheme.fromSeed` (tohum `#1E6FD9`). Açık/koyu tema aynı fonksiyondan.

### `DevicesScreen`

- `AppBar` başlığı `devicesTitle` ("Cihazlar"), gövde ortasında `devicesEmpty` ("Henüz eşleşmiş cihaz yok"). Faz 1'de keşif ve eşleşmiş cihaz listesi buraya gelir.

## Değişiklik Geçmişi

| Tarih | Faz/Adım | Değişiklik |
|---|---|---|
| 2026-12-11 | Faz 0 / Task 7 | Paket oluşturuldu: tema, Türkçe l10n, DevicesScreen |
