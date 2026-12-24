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

// guardMissing: sürüm indirme sayfasında yok. Öteki çıkış kodları oyun kolu kurulumuyla aynıdır.
const guardMissing = 15

func guardExitCode(err error) int {
	if err != nil && driversetup.ReasonOf(err) == driversetup.ReasonDownload {
		return guardMissing
	}
	return padExitCode(false, err)
}

func installNetworkGuard() int {
	if !windows.GetCurrentProcessToken().IsElevated() {
		fmt.Fprintln(os.Stderr, "Bu komut yönetici olarak çalıştırılmalı")
		return 5
	}
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, "Program yolu bulunamadı:", err)
		return 1
	}
	err = driversetup.NewGuard(filepath.Dir(exe), driversetup.GuardWindows, driversetup.GuardVersion).Install(context.Background())
	if err != nil {
		fmt.Fprintln(os.Stderr, "Güvenlik ağı kurulamadı:", err)
	} else {
		fmt.Println("Güvenlik ağı kurulu.")
	}
	return guardExitCode(err)
}

func uninstallNetworkGuard() int {
	if !windows.GetCurrentProcessToken().IsElevated() {
		fmt.Fprintln(os.Stderr, "Bu komut yönetici olarak çalıştırılmalı")
		return 5
	}
	program, err := driversetup.GuardProgram()
	if err == nil {
		err = driversetup.RemoveGuard(driversetup.GuardWindows, program, driversetup.GuardVersion)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "Güvenlik ağı kaldırılamadı:", err)
	} else {
		fmt.Println("Güvenlik ağı kaldırıldı.")
	}
	return guardExitCode(err)
}

func networkGuardStatus() int {
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	s := driversetup.ReadGuardStatus(filepath.Dir(exe), driversetup.GuardVersion(), driversetup.GuardWindows.Running())
	if err := json.NewEncoder(os.Stdout).Encode(s); err != nil {
		return 1
	}
	return 0
}
