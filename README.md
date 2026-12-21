# Remote Control

Kişisel uzaktan kontrol sistemi: telefondan Windows PC'yi (güç, dosyalar, işlemler, canlı ekran), PC'den Android telefonu yönetir. Yerel ağda çalışır; dışarıdan erişim Tailscale/OpenVPN ile.

| Klasör | Proje |
|---|---|
| `windows-agent/` | Go — Windows servisi (`rc-service`) + oturum yardımcısı (`rc-session`) |
| `desktop-app/` | Flutter — Windows kumanda uygulaması |
| `mobile-app/` | Flutter + Kotlin — Android uygulaması ve ajanı |
| `packages/rc_core/` | Dart — ortak protokol ve ağ katmanı |
| `packages/rc_ui/` | Flutter — ortak ekranlar, tema, Türkçe metinler |
| `protocol/` | Protokol şartnamesi ve test vektörleri |

**Kurulum ve kullanım: [docs/user-guide.md](docs/user-guide.md)**

Gidişat, tasarım, kararlar ve kurallar: **[docs/README.md](docs/README.md)**
