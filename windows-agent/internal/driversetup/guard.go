package driversetup

import (
	"context"
	"os"
	"path/filepath"
	"time"
)

// Guard Güvenlik ağı motorudur (ADR-0088). Özet, network-guard'ın bu sürümdeki
// `scripts/release.sh` çıktısıdır; aynı kaynaktan her bilgisayarda aynı dosya çıkar. Android
// uygulaması aynı sürümü kurar (GuardInstaller.kt).
var Guard = Package{
	Version: "1.1.0",
	URL:     "https://github.com/ismail-cankaya/network-guard/releases/download/v1.1.0/netguard.exe",
	SHA256:  "3ef3ff20dfdbebff7aa8bb8b9e0fe9ca4a29da66c2ee1f8b50d62f85a113ee04",
}

const (
	// GuardDirName kurulum klasöründeki alt klasördür: yalnız yönetici yazabilir.
	GuardDirName = "netguard-setup"

	guardExe = "netguard.exe"
)

// GuardInstaller eklentinin motorunu (Güvenlik ağı, Dijital denge) indirir, denetler ve kendi `install` komutuyla kurdurur.
type GuardInstaller struct {
	*Installer
	Package Package
	// Installed kurulu sürümdür; kurulu değilse boş.
	Installed func() string
	exe       string // indirilen dosyanın adı
}

// NewGuard, exeDir'deki (rc-service.exe'nin klasörü) kurulum için hazırlar.
func NewGuard(exeDir string, os Platform, installed func() string) *GuardInstaller {
	return newPlugin(filepath.Join(exeDir, GuardDirName), guardExe, Guard, os, installed)
}

func newPlugin(dir, exe string, p Package, os Platform, installed func() string) *GuardInstaller {
	i := &Installer{Dir: dir, OS: os, Now: time.Now, stall: stallTimeout}
	return &GuardInstaller{Installer: i, Package: p, Installed: installed, exe: exe}
}

// Install kurar ya da günceller. Güncel ya da daha yeni sürüme dokunulmaz.
func (g *GuardInstaller) Install(ctx context.Context) (err error) {
	release, ok := g.OS.Lock()
	if !ok {
		return fail(ReasonBusy, "kurulum zaten sürüyor")
	}
	defer release()
	if !older(g.Installed(), g.Package.Version) {
		return nil
	}
	if err := os.MkdirAll(g.Dir, 0o755); err != nil {
		return fail(ReasonFailed, "klasör: %w", err)
	}
	defer func() {
		os.Remove(g.path(g.exe))
		p := Progress{Step: StepDone, Percent: 100}
		if err != nil {
			p = Progress{Step: StepFailed, Reason: ReasonOf(err)}
		}
		g.report(p)
	}()
	err = g.download(ctx, g.Package, g.path(g.exe), func(pct int) {
		g.report(Progress{Step: StepDownload, Percent: pct})
	})
	if err != nil {
		return err
	}
	g.report(Progress{Step: StepInstall})
	code, err := g.OS.Run(g.path(g.exe), "install")
	if err != nil {
		return fail(ReasonInstaller, "başlatılamadı: %w", err)
	}
	if code != 0 {
		return fail(ReasonInstaller, "çıkış kodu %d", code)
	}
	if older(g.Installed(), g.Package.Version) {
		return fail(ReasonInstaller, "kurulum bitti ama yeni sürüm görünmüyor")
	}
	return nil
}

// RemoveGuard motoru kendi `uninstall` komutuyla kaldırır; kurulu değilse bir şey yapmaz.
func RemoveGuard(os Platform, program string, installed func() string) error {
	release, ok := os.Lock()
	if !ok {
		return fail(ReasonBusy, "kurulum sürüyor")
	}
	defer release()
	if installed() == "" {
		return nil
	}
	code, err := os.Run(program, "uninstall")
	if err != nil {
		return fail(ReasonInstaller, "başlatılamadı: %w", err)
	}
	if code != 0 || installed() != "" {
		return fail(ReasonInstaller, "kaldırma bitmedi, çıkış kodu %d", code)
	}
	return nil
}

// GuardStatus, `rc-service network-guard-status` ve `digital-balance-status` çıktısıdır.
type GuardStatus struct {
	Installed string `json:"installed"` // sürüm; kurulu değilse boş
	Wanted    string `json:"wanted"`
	Running   bool   `json:"running"`
	Progress
}

// ReadGuardStatus kurulu sürümü ve süren kurulumu okur; yönetici gerekmez.
func ReadGuardStatus(exeDir, installed string, running bool) GuardStatus {
	p, _ := readProgress(filepath.Join(exeDir, GuardDirName))
	return GuardStatus{Installed: installed, Wanted: Guard.Version, Running: running, Progress: p}
}
