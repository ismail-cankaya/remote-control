package driversetup

import "path/filepath"

// Balance Dijital denge motorudur (ADR-0099). Özet, digital-balance'ın bu sürümdeki
// `scripts/release.sh` çıktısıdır; aynı kaynaktan her bilgisayarda aynı dosya çıkar.
var Balance = Package{
	Version: "1.1.0",
	URL:     "https://github.com/ismail-cankaya/digital-balance/releases/download/v1.1.0/digitalbalance.exe",
	SHA256:  "2ac8bfbf3fe7daec97747574597c3b5be188d19faff3667205757bf77995153e",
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
