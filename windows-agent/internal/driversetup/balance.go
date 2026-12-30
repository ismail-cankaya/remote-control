package driversetup

import "path/filepath"

// Balance Dijital denge motorudur (ADR-0099). Özet, digital-balance'ın bu sürümdeki
// `scripts/release.sh` çıktısıdır; aynı kaynaktan her bilgisayarda aynı dosya çıkar.
var Balance = Package{
	Version: "1.3.0",
	URL:     "https://github.com/ismail-cankaya/digital-balance/releases/download/v1.3.0/digitalbalance.exe",
	SHA256:  "ff59e2ca159551e6593809ba7c78be3ef736ebd732b2b5921e21144b1208959f",
}

const (
	// BalanceDirName kurulum klasöründeki alt klasördür: yalnız yönetici yazabilir.
	BalanceDirName = "digitalbalance-setup"

	balanceExe = "digitalbalance.exe"
)

// NewBalance, exeDir'deki (rc-service.exe'nin klasörü) kurulum için hazırlar.
func NewBalance(exeDir string, os Platform, installed func() string) *GuardInstaller {
	return newPlugin(filepath.Join(exeDir, BalanceDirName), balanceExe, Balance, os, installed)
}

// ReadBalanceStatus kurulu sürümü ve süren kurulumu okur; yönetici gerekmez.
func ReadBalanceStatus(exeDir, installed string, running bool) GuardStatus {
	p, _ := readProgress(filepath.Join(exeDir, BalanceDirName))
	return GuardStatus{Installed: installed, Wanted: Balance.Version, Running: running, Progress: p}
}
