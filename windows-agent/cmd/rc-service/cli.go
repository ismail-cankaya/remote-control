package main

import (
	"errors"
	"fmt"

	"remotecontrol/windows-agent/internal/config"
)

// command, rc-service komut satırı alt komutudur.
type command string

const (
	cmdInstall    command = "install"
	cmdUninstall  command = "uninstall"
	cmdRun        command = "run"
	cmdDebug      command = "debug"
	cmdVersion    command = "version"
	cmdExportLogs command = "export-logs"
	cmdPadInstall command = "install-gamepad-driver"
	cmdPadStatus  command = "gamepad-driver-status"
	cmdApproval   command = "approval"

	cmdGuardInstall command = "install-network-guard"
	cmdGuardRemove  command = "uninstall-network-guard"
	cmdGuardStatus  command = "network-guard-status"

	cmdBalanceInstall command = "install-digital-balance"
	cmdBalanceRemove  command = "uninstall-digital-balance"
	cmdBalanceStatus  command = "digital-balance-status"

	cmdUpdateCheck   command = "check-update"
	cmdUpdateInstall command = "install-update"
	cmdUpdateStatus  command = "update-status"
)

const usage = `kullanım: rc-service <komut>

komutlar:
  install     servisi kurar ve başlatır (yönetici gerekir)
  uninstall   servisi durdurur ve kaldırır (yönetici gerekir)
  run         servis olarak çalışır (Windows servis yöneticisi kullanır)
  debug       konsolda servis gibi çalışır; Ctrl+C ile durur (yönetici gerekir)
  export-logs <yeni zip yolu>
              günlükleri yeni bir zip dosyasına kopyalar (yönetici gerekir)
  install-gamepad-driver
              oyun kolu sürücüsünü indirir, denetler ve kurar (yönetici gerekir)
  gamepad-driver-status
              oyun kolu sürücüsünün durumunu JSON olarak yazdırır
  install-network-guard
              Güvenlik ağı motorunu indirir, denetler, kurar ya da günceller (yönetici gerekir)
  uninstall-network-guard
              Güvenlik ağı motorunu ve kurallarını kaldırır (yönetici gerekir)
  network-guard-status
              Güvenlik ağı motorunun kurulumunu JSON olarak yazdırır
  install-digital-balance
              Dijital denge motorunu indirir, denetler, kurar ya da günceller (yönetici gerekir)
  uninstall-digital-balance
              Dijital denge motorunu, sınırlarını ve sürelerini kaldırır (yönetici gerekir)
  digital-balance-status
              Dijital denge motorunun kurulumunu JSON olarak yazdırır
  check-update
              yayımlanmış yeni sürüm var mı, JSON olarak yazdırır
  install-update
              yeni sürümü indirir, denetler ve kurulumunu başlatır (yönetici gerekir)
  update-status
              süren ya da son güncellemenin durumunu JSON olarak yazdırır
  approval password|prompt
              Yönetici Modu'nun onay yöntemini değiştirir (yönetici gerekir);
              Windows parolası olmayan hesap için: prompt
  version     sürümü yazdırır`

// parseCommand, komut satırı argümanlarından (program adı hariç) komutu çıkarır.
func parseCommand(args []string) (command, error) {
	if len(args) == 0 {
		return "", errors.New(usage)
	}
	switch args[0] {
	case "install":
		return cmdInstall, nil
	case "uninstall":
		return cmdUninstall, nil
	case "run":
		return cmdRun, nil
	case "debug":
		return cmdDebug, nil
	case "export-logs":
		return cmdExportLogs, nil
	case "install-gamepad-driver":
		return cmdPadInstall, nil
	case "gamepad-driver-status":
		return cmdPadStatus, nil
	case "install-network-guard":
		return cmdGuardInstall, nil
	case "uninstall-network-guard":
		return cmdGuardRemove, nil
	case "network-guard-status":
		return cmdGuardStatus, nil
	case "install-digital-balance":
		return cmdBalanceInstall, nil
	case "uninstall-digital-balance":
		return cmdBalanceRemove, nil
	case "digital-balance-status":
		return cmdBalanceStatus, nil
	case "check-update":
		return cmdUpdateCheck, nil
	case "install-update":
		return cmdUpdateInstall, nil
	case "update-status":
		return cmdUpdateStatus, nil
	case "approval":
		if len(args) != 2 || !config.ValidElevationMethod(args[1]) {
			return "", errors.New(usage)
		}
		return cmdApproval, nil
	case "version", "--version", "-version":
		return cmdVersion, nil
	}
	return "", fmt.Errorf("bilinmeyen komut: %s\n\n%s", args[0], usage)
}
