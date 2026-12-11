// rc-service, uzaktan kontrol ajanının Windows servisidir (LocalSystem).
// Faz 0: kurulur, başlar, log yazar, durur. Ağ dinleyicisi Faz 1'de eklenir.
package main

import (
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/eventlog"

	"remotecontrol/windows-agent/internal/logging"
	"remotecontrol/windows-agent/internal/paths"
	"remotecontrol/windows-agent/internal/secdir"
	"remotecontrol/windows-agent/internal/service"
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
		if err := service.Install(exe); err != nil {
			fmt.Fprintln(os.Stderr, userMessage(err))
			return 1
		}
		fmt.Printf("Servis kuruldu ve başlatıldı: %s\n", service.Name)
		return 0
	case cmdUninstall:
		if err := service.Uninstall(); err != nil {
			fmt.Fprintln(os.Stderr, userMessage(err))
			return 1
		}
		fmt.Printf("Servis kaldırıldı: %s\n", service.Name)
		return 0
	case cmdRun:
		return runService(false)
	case cmdDebug:
		return runService(true)
	}
	return 2
}

func userMessage(err error) string {
	switch {
	case errors.Is(err, service.ErrAccessDenied):
		return "Bu komut yönetici olarak çalıştırılmalı"
	case errors.Is(err, service.ErrAlreadyInstalled):
		return "Servis zaten kurulu"
	case errors.Is(err, service.ErrNotInstalled):
		return "Servis kurulu değil"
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

	if err := service.Run(isDebug, log, service.Idle); err != nil {
		log.Error("servis çalıştırılamadı", "err", err)
		return 1
	}
	return 0
}
