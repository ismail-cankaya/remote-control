// rc-service, uzaktan kontrol ajanının Windows servisidir (LocalSystem).
// Faz 1: TLS kontrol kanalı, yerel yönetim kanalı, eşleştirme ve mDNS duyurusu (agent.Run).
package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os"
	"path/filepath"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/eventlog"

	"remotecontrol/windows-agent/internal/agent"
	"remotecontrol/windows-agent/internal/config"
	"remotecontrol/windows-agent/internal/logging"
	"remotecontrol/windows-agent/internal/paths"
	"remotecontrol/windows-agent/internal/secdir"
	"remotecontrol/windows-agent/internal/service"
	"remotecontrol/windows-agent/internal/session"
	"remotecontrol/windows-agent/internal/version"
)

func main() {
	os.Exit(realMain())
}

func realMain() int {
	isService, err := svc.IsWindowsService()
	if err != nil {
		fmt.Fprintln(os.Stderr, "Servis ortamı algılanamadı:", err)
		return 1
	}
	if isService {
		return runService(false)
	}

	cmd, err := parseCommand(os.Args[1:])
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 2
	}

	switch cmd {
	case cmdVersion:
		fmt.Println("rc-service " + version.Version)
		return 0
	case cmdInstall:
		exe, err := os.Executable()
		if err != nil {
			fmt.Fprintln(os.Stderr, "Program yolu bulunamadı:", err)
			return 1
		}
		port := config.DefaultPort
		if dir, err := paths.DataDir(); err == nil {
			if cfg, err := config.Load(filepath.Join(dir, "config.json")); err == nil {
				port = cfg.Port
			}
		}
		if err := service.Install(exe, port); err != nil {
			fmt.Fprintln(os.Stderr, userMessage(err))
			return exitCode(err)
		}
		fmt.Printf("Servis kuruldu ve başlatıldı: %s\n", service.Name)
		return 0
	case cmdUninstall:
		if err := service.Uninstall(); err != nil {
			fmt.Fprintln(os.Stderr, userMessage(err))
			return exitCode(err)
		}
		fmt.Printf("Servis kaldırıldı: %s\n", service.Name)
		return 0
	case cmdExportLogs:
		target, err := exportTarget(os.Args[1:])
		if err != nil {
			fmt.Fprintln(os.Stderr, err)
			return 2
		}
		dir, err := paths.LogDir()
		if err == nil {
			err = exportLogs(dir, target)
		}
		if err != nil {
			fmt.Fprintln(os.Stderr, "Günlükler kopyalanamadı:", err)
			return 1
		}
		fmt.Println("Günlükler kopyalandı:", target)
		return 0
	case cmdApproval:
		dir, err := paths.DataDir()
		if err == nil {
			err = setApproval(filepath.Join(dir, "config.json"), os.Args[2])
		}
		if err != nil {
			fmt.Fprintln(os.Stderr, "Onay yöntemi değiştirilemedi (yönetici olarak çalıştırın):", err)
			return 1
		}
		fmt.Println("Onay yöntemi kaydedildi. Hizmet yeniden başlayınca geçerli olur.")
		return 0
	case cmdPadInstall:
		return installGamepadDriver()
	case cmdPadStatus:
		return gamepadDriverStatus()
	case cmdGuardInstall:
		return networkGuard.install()
	case cmdGuardRemove:
		return networkGuard.uninstall()
	case cmdGuardStatus:
		return networkGuard.printStatus()
	case cmdBalanceInstall:
		return digitalBalance.install()
	case cmdBalanceRemove:
		return digitalBalance.uninstall()
	case cmdBalanceStatus:
		return digitalBalance.printStatus()
	case cmdUpdateCheck:
		return checkUpdate()
	case cmdUpdateInstall:
		return installUpdate()
	case cmdUpdateStatus:
		return updateStatus()
	case cmdRun:
		return runService(false)
	case cmdDebug:
		return runService(true)
	}
	return 2
}

// setApproval, yerel kanala girilemediğinde (Windows parolası yok) onay yöntemini değiştirir.
// Dosyayı yalnız SYSTEM ve yöneticiler yazabilir.
func setApproval(path, method string) error {
	s, err := config.OpenSettings(path)
	if err != nil {
		return err
	}
	return s.SetElevationMethod(method)
}

// exitCode, install/uninstall hatasının çıkış kodudur; kurulum paketi bunlara göre davranır
// (installer/remote-control.iss): 0 tamam, 1 diğer, 2 kullanım, 3 kurulu değil,
// 4 silinmek üzere işaretli (yeniden başlatma gerekir), 5 yönetici gerekli, 6 zaten kurulu.
func exitCode(err error) int {
	switch {
	case err == nil:
		return 0
	case errors.Is(err, service.ErrNotInstalled):
		return 3
	case errors.Is(err, service.ErrMarkedForDelete):
		return 4
	case errors.Is(err, service.ErrAccessDenied):
		return 5
	case errors.Is(err, service.ErrAlreadyInstalled):
		return 6
	}
	return 1
}

func userMessage(err error) string {
	switch {
	case errors.Is(err, service.ErrAccessDenied):
		return "Bu komut yönetici olarak çalıştırılmalı"
	case errors.Is(err, service.ErrAlreadyInstalled):
		return "Servis zaten kurulu"
	case errors.Is(err, service.ErrNotInstalled):
		return "Servis kurulu değil"
	case errors.Is(err, service.ErrMarkedForDelete):
		return "Servis silinmek üzere işaretlendi; bilgisayarı yeniden başlatın"
	}
	return "Hata: " + err.Error()
}

// reportStartupError, log dosyası açılamadan oluşan hatayı konsola ve (servis olarak
// çalışırken) Windows olay günlüğüne yazar.
func reportStartupError(isDebug bool, msg string) {
	fmt.Fprintln(os.Stderr, msg)
	if isDebug {
		return
	}
	if el, err := eventlog.Open(service.Name); err == nil {
		_ = el.Error(1, msg)
		el.Close()
	}
}

func runService(isDebug bool) int {
	if isDebug && !windows.GetCurrentProcessToken().IsElevated() {
		// Yöneticisiz debug, veri klasörünü kullanıcı sahipli oluşturur; servis onu güvenilmez sayar.
		fmt.Fprintln(os.Stderr, "debug modu yönetici olarak çalıştırılmalı")
		return 1
	}
	dataDir, err := paths.DataDir()
	if err != nil {
		reportStartupError(isDebug, err.Error())
		return 1
	}
	logDir := filepath.Join(dataDir, "logs")
	for _, dir := range []string{dataDir, logDir} {
		if err := secdir.Ensure(dir, secdir.ProductionOptions()); err != nil {
			reportStartupError(isDebug, "Veri klasörü güvenli değil: "+err.Error())
			return 1
		}
	}
	var extra []io.Writer
	if isDebug {
		extra = append(extra, os.Stderr)
	}
	log, closer, err := logging.Open(filepath.Join(logDir, "service.log"), extra...)
	if err != nil {
		reportStartupError(isDebug, "Log dosyası açılamadı: "+err.Error())
		return 1
	}
	defer closer.Close()

	helperExe, err := session.HelperExe()
	if err != nil {
		log.Warn("oturum yardımcısı yolu bulunamadı; kilit ve ses kullanılamayacak", "err", err)
		helperExe = ""
	}
	sessionEvents := make(chan struct{}, 1)
	onSessionChange := func() {
		select {
		case sessionEvents <- struct{}{}:
		default:
		}
	}
	worker := func(ctx context.Context, log *slog.Logger) error {
		go finishUpdate(ctx)
		return agent.Run(ctx, log, agent.Options{
			DataDir: dataDir, SecDir: secdir.ProductionOptions(),
			HelperExe: helperExe, SessionEvents: sessionEvents,
		})
	}
	if err := service.Run(isDebug, log, worker, onSessionChange); err != nil {
		log.Error("servis çalıştırılamadı", "err", err)
		reportStartupError(isDebug, "Servis çalıştırılamadı: "+err.Error())
		return 1
	}
	return 0
}
