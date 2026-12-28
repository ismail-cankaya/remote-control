# ADR-0100: Eklentiler kurulum ekranından da kurulur

- **Durum:** Kabul
- **Tarih:** 2026-12-28
- **Karar veren:** Kullanıcı (kurulum ekranında iki tik, varsayılan işaretli); ayrıntılar öneri

## Bağlam
Dijital denge ve Güvenlik ağı yalnız uygulamadan kuruluyordu ([ADR-0088](0088-network-guard-install.md), [ADR-0099](0099-digital-balance-plugin.md)). 6.5.0'a geçende Dijital denge kurulmadığı için kayboldu.

## Karar
1. Windows kurulum ekranında iki eklentinin birer tiki vardır; varsayılan işaretlidir, kullanıcı kaldırabilir. Bu, ADR-0088'in "kurulum paketine koymak" seçeneğini reddeden kararını Windows için değiştirir.
2. Motorlar pakete konmaz: servis kurulduktan sonra uygulamadaki **Kur** ile aynı komut çalışır (`rc-service install-digital-balance`, `install-network-guard`); sabit SHA-256 denetimi aynıdır.
3. Güncel ya da daha yeni eklentiye dokunulmaz, eskisi güncellenir. İşareti kaldırmak kurulu eklentiyi kaldırmaz.
4. Eklenti kurulamazsa (ör. internet yok) nedeni yazılır; Remote Control kurulumu tamamlanır.
5. Uygulama içinden güncelleme sessizdir (`/RCUPDATE=1`, [ADR-0094](0094-in-app-update.md)): ekran görünmediği için eklenti kurulmaz.

## Sonuçlar
- Kurulum bir sonraki çalıştırmada son seçimi hatırlar (Inno Setup).
- Remote Control'ü kaldırmak eklentileri kaldırmaz.
