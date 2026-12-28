package driversetup

import "path/filepath"

// Balance Dijital denge motorudur (ADR-0099). Özet, digital-balance'ın bu sürümdeki
// `scripts/release.sh` çıktısıdır; aynı kaynaktan her bilgisayarda aynı dosya çıkar.
var Balance = Package{
	Version: "1.0.0",
	URL:     "https://github.com/ismail-cankaya/digital-balance/releases/download/v1.0.0/digitalbalance.exe",
	SHA256:  "7f703651c5b347d81dd94a166fd85e2cd1647bd959ab53ed645dc9f03c0b44df",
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
