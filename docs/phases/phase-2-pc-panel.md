# Faz 2 — PC Kontrol Paneli

| | |
|---|---|
| **Branch** | `phase-2-pc-panel` |
| **Durum** | ⏳ Bekliyor |
| **Projeler** | `windows-agent`, `mobile-app`, `packages/rc_ui`, `protocol` |

## Amaç
Telefondan PC'nin güç, sistem bilgisi, işlemler ve ses kontrolü. Oturum yardımcısı (`rc-session`) ve servis ↔ yardımcı IPC ilk kez devreye girer.

## Kabul Ölçütleri (faz sonu demo)
- [ ] Kapat / yeniden başlat (gecikme + iptal) / uyku / hazırda beklet / oturumu kapat telefondan çalışıyor; onay penceresiyle.
- [ ] Sistem bilgisi kartları (CPU, RAM, disk, ağ, çalışma süresi, pil).
- [ ] İşlem listesi, arama, sonlandırma.
- [ ] `rc-session` oturumda başlıyor, servisle named pipe üzerinden konuşuyor; kilitle, ses seviyesi, sessiz, medya tuşları çalışıyor.
- [ ] Oturum yokken `device.capabilities` ekran/ses/kilit için "oturum yok" bildiriyor, arayüz butonları buna göre davranıyor.
- [ ] **Telefondan yeniden başlatılan PC, oturum açılmadan tekrar erişilebilir.**

## Adımlar
> Ayrıntılı uygulama planı bu faz başlarken buraya yazılır (çevik: önceki fazın gözden geçirmesinden çıkanlara göre). Örnek biçim: [Faz 0](phase-0-skeleton.md).

## İlerleme Notları

## Gözden Geçirme
