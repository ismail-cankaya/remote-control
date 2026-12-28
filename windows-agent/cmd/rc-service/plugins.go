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

// plugin, rc-service'in kurduğu ayrı motordur (ADR-0088, ADR-0099).
type plugin struct {
	name      string
	windows   driversetup.Windows
	installer func(exeDir string, os driversetup.Platform, installed func() string) *driversetup.GuardInstaller
	installed func() string
	program   func() (string, error)
	status    func(exeDir, installed string, running bool) driversetup.GuardStatus
}

var (
	networkGuard = plugin{"Güvenlik ağı", driversetup.GuardWindows, driversetup.NewGuard,
		driversetup.GuardVersion, driversetup.GuardProgram, driversetup.ReadGuardStatus}
	digitalBalance = plugin{"Dijital denge", driversetup.BalanceWindows, driversetup.NewBalance,
		driversetup.BalanceVersion, driversetup.BalanceProgram, driversetup.ReadBalanceStatus}
)

func (p plugin) install() int {
	if !windows.GetCurrentProcessToken().IsElevated() {
		fmt.Fprintln(os.Stderr, "Bu komut yönetici olarak çalıştırılmalı")
		return 5
	}
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, "Program yolu bulunamadı:", err)
		return 1
	}
	err = p.installer(filepath.Dir(exe), p.windows, p.installed).Install(context.Background())
	if err != nil {
		fmt.Fprintln(os.Stderr, p.name, "kurulamadı:", err)
	} else {
		fmt.Println(p.name, "kurulu.")
	}
	return guardExitCode(err)
}

func (p plugin) uninstall() int {
	if !windows.GetCurrentProcessToken().IsElevated() {
		fmt.Fprintln(os.Stderr, "Bu komut yönetici olarak çalıştırılmalı")
		return 5
	}
	program, err := p.program()
	if err == nil {
		err = driversetup.RemoveGuard(p.windows, program, p.installed)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, p.name, "kaldırılamadı:", err)
	} else {
		fmt.Println(p.name, "kaldırıldı.")
	}
	return guardExitCode(err)
}

func (p plugin) printStatus() int {
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	if err := json.NewEncoder(os.Stdout).Encode(p.status(filepath.Dir(exe), p.installed(), p.windows.Running())); err != nil {
		return 1
	}
	return 0
}
