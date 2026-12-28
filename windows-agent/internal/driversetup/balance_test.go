package driversetup

import (
	"context"
	"os"
	"slices"
	"strings"
	"testing"
)

func TestDijitalDengeKurulumu(t *testing.T) {
	e := newEnv(t)
	e.os.after = Balance.Version
	b := NewBalance(e.exe, e.os, func() string { return e.os.version })
	b.Client = e.Client
	b.Package = Package{Balance.Version, e.Usbip.URL, e.Usbip.SHA256}
	e.os.atRun = func() {
		if fileHash(b.path(balanceExe)) != b.Package.SHA256 {
			t.Error("denetlenmemiş dosya çalıştırıldı")
		}
	}
	if err := b.Install(context.Background()); err != nil {
		t.Fatal(err)
	}
	if len(e.os.runs) != 1 || !slices.Equal(e.os.runs[0], []string{"digitalbalance.exe", "install"}) {
		t.Fatalf("çalıştırılan = %v", e.os.runs)
	}
	if _, err := os.Stat(b.path(balanceExe)); err == nil {
		t.Error("indirilen dosya kaldı")
	}
	if s := ReadBalanceStatus(e.exe, e.os.version, false); s.Installed != Balance.Version || s.Step != StepDone || s.Wanted != Balance.Version {
		t.Errorf("durum = %+v", s)
	}
	if s := ReadGuardStatus(e.exe, "", false); s.Step != "" {
		t.Errorf("Güvenlik ağının durumuna karıştı: %+v", s)
	}
}

func TestDijitalDengeSabitleri(t *testing.T) {
	if len(Balance.SHA256) != 64 || !strings.HasSuffix(Balance.URL, "/v"+Balance.Version+"/digitalbalance.exe") {
		t.Errorf("paket = %+v", Balance)
	}
}
