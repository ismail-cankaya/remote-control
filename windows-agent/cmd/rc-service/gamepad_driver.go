package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/driversetup"
)

// Kol sürücüsü kurulumunun çıkış kodları; kurulum paketi (installer/remote-control.iss) ve
// masaüstü uygulaması bunlara göre davranır. 5: yönetici gerekli ([exitCode] ile aynı).
const (
	padRestart   = 10 // kuruldu, PC yeniden başlatılmalı
	padOffline   = 11 // indirilemedi
	padUntrusted = 12 // özet ya da imza tutmadı; kurulmadı
	padInstaller = 13 // sürücünün kurulum programı hata verdi
	padBusy      = 14 // başka bir kurulum sürüyor
)

func padExitCode(restart bool, err error) int {
	if err == nil {
		if restart {
			return padRestart
		}
		return 0
	}
	switch driversetup.ReasonOf(err) {
	case driversetup.ReasonOffline, driversetup.ReasonDownload:
		return padOffline
	case driversetup.ReasonHash, driversetup.ReasonSignature:
		return padUntrusted
	case driversetup.ReasonInstaller:
		return padInstaller
	case driversetup.ReasonBusy:
		return padBusy
	}
	return 1
}

func installGamepadDriver() int {
	if !windows.GetCurrentProcessToken().IsElevated() {
		fmt.Fprintln(os.Stderr, "Bu komut yönetici olarak çalıştırılmalı")
		return 5
	}
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, "Program yolu bulunamadı:", err)
		return 1
	}
	restart, err := driversetup.New(filepath.Dir(exe), driversetup.Windows{}).Install(context.Background())
	switch {
	case err != nil:
		fmt.Fprintln(os.Stderr, "Oyun kolu sürücüsü kurulamadı:", err)
	case restart:
		fmt.Println("Oyun kolu sürücüsü kuruldu; bilgisayarı yeniden başlatın.")
	default:
		fmt.Println("Oyun kolu sürücüsü kurulu.")
	}
	return padExitCode(restart, err)
}

func gamepadDriverStatus() int {
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	s := driversetup.ReadStatus(filepath.Dir(exe), driversetup.Windows{}.UsbipVersion(), driversetup.Windows{}.Running(), driversetup.BootTime())
	if err := json.NewEncoder(os.Stdout).Encode(s); err != nil {
		return 1
	}
	return 0
}
