// rc-service, uzaktan kontrol ajanının Windows servisidir (LocalSystem).
// Faz 0: kurulur, başlar, log yazar, durur. Ağ dinleyicisi Faz 1'de eklenir.
package main

import (
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"

	"golang.org/x/sys/windows/svc"

	"remotecontrol/windows-agent/internal/logging"
	"remotecontrol/windows-agent/internal/paths"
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

func runService(isDebug bool) int {
	logDir, err := paths.LogDir()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	var extra []io.Writer
	if isDebug {
		extra = append(extra, os.Stderr)
	}
	log, closer, err := logging.Open(filepath.Join(logDir, "service.log"), extra...)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Log dosyası açılamadı:", err)
		return 1
	}
	defer closer.Close()

	if err := service.Run(isDebug, log, service.Idle); err != nil {
		log.Error("servis çalıştırılamadı", "err", err)
		return 1
	}
	return 0
}
