# ADR-0013: Android "Ekran paylaşımını açık tut" ayarı

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-10
- **Karar veren:** Kullanıcı

## Bağlam
Android 14+ MediaProjection izni tek kullanımlıktır; her yayın oturumu telefonda onay ister.

## Karar
Telefonda "Ekran paylaşımını açık tut" ayarı, **varsayılan kapalı**.
- Kapalı: izleyici ayrılınca yakalama durur; sonraki izlemede onay gerekir; kumanda "Telefonda onay bekleniyor" gösterir.
- Açık: yakalama sürer, kodlayıcı duraklar; ekran kaydı göstergesi ve bildirim açık kalır; bildirimden durdurulabilir.

## Sonuçlar
- Olumlu: Kullanıcı gizlilik/pil ile kolaylık arasında seçer; izleme her zaman görünür.
- Olumsuz: Kapalı modda telefon başında kimse yokken ekran izleme başlatılamaz.
