package driversetup

import (
	"context"
	"errors"
	"os"
	"slices"
	"strings"
	"testing"
)

func newGuardEnv(t *testing.T, installed string) (*env, *GuardInstaller) {
	e := newEnv(t)
	e.os.version, e.os.after = installed, "0.8.0"
	g := NewGuard(e.exe, e.os, func() string { return e.os.version })
	g.Client = e.Client
	g.Package = Package{"0.8.0", e.Usbip.URL, e.Usbip.SHA256}
	return e, g
}

func TestGüvenlikAğıKurulumu(t *testing.T) {
	for _, before := range []string{"", "0.7.0"} {
		e, g := newGuardEnv(t, before)
		e.os.atRun = func() {
			if fileHash(g.path(guardExe)) != g.Package.SHA256 {
				t.Error("denetlenmemiş dosya çalıştırıldı")
			}
		}
		if err := g.Install(context.Background()); err != nil || !e.os.released {
			t.Fatal(err)
		}
		if len(e.os.runs) != 1 || !slices.Equal(e.os.runs[0], []string{"netguard.exe", "install"}) {
			t.Fatalf("çalıştırılan = %v", e.os.runs)
		}
		if _, err := os.Stat(g.path(guardExe)); err == nil {
			t.Error("indirilen dosya kaldı")
		}
		if s := ReadGuardStatus(e.exe, e.os.version, false); s.Installed != "0.8.0" || s.Step != StepDone || s.Wanted != Guard.Version {
			t.Fatalf("durum = %+v", s)
		}
	}
}

func TestGüvenlikAğıHataları(t *testing.T) {
	for name, tc := range map[string]struct {
		change func(e *env, g *GuardInstaller)
		want   string
		runs   int
	}{
		"özet":      {func(e *env, g *GuardInstaller) { g.Package.SHA256 = hash("başka") }, ReasonHash, 0},
		"imza":      {func(e *env, g *GuardInstaller) { e.os.sigErr = errors.New("bozuk") }, ReasonSignature, 0},
		"404":       {func(e *env, g *GuardInstaller) { g.Package.URL += "x" }, ReasonDownload, 0},
		"internet":  {func(e *env, g *GuardInstaller) { g.Package.URL = "http://127.0.0.1:1/x" }, ReasonOffline, 0},
		"eşzamanlı": {func(e *env, g *GuardInstaller) { e.os.busy = true }, ReasonBusy, 0},
		"kod":       {func(e *env, g *GuardInstaller) { e.os.code = 1 }, ReasonInstaller, 1},
		"görünmez":  {func(e *env, g *GuardInstaller) { e.os.after = "" }, ReasonInstaller, 1},
	} {
		t.Run(name, func(t *testing.T) {
			e, g := newGuardEnv(t, "")
			tc.change(e, g)
			if err := g.Install(context.Background()); ReasonOf(err) != tc.want || err == nil {
				t.Fatalf("hata = %v", err)
			}
			if len(e.os.runs) != tc.runs {
				t.Fatalf("çalıştırılan = %v", e.os.runs)
			}
		})
	}
}

func TestGüvenlikAğıGüncelseDokunulmaz(t *testing.T) {
	for _, v := range []string{"0.8.0", "1.0.0"} {
		e, g := newGuardEnv(t, v)
		if err := g.Install(context.Background()); err != nil || len(e.hits) != 0 || len(e.os.runs) != 0 {
			t.Fatalf("%s: %v %v %v", v, err, e.hits, e.os.runs)
		}
	}
}

func TestGüvenlikAğıKaldırma(t *testing.T) {
	for name, tc := range map[string]struct {
		installed, after string
		code             int
		busy             bool
		want             string
		runs             int
	}{
		"kaldırır":     {installed: "1.0.0", runs: 1},
		"kurulu değil": {},
		"kod":          {installed: "1.0.0", code: 1, want: ReasonInstaller, runs: 1},
		"kaldı":        {installed: "1.0.0", after: "1.0.0", want: ReasonInstaller, runs: 1},
		"eşzamanlı":    {installed: "1.0.0", busy: true, want: ReasonBusy},
	} {
		t.Run(name, func(t *testing.T) {
			e := newEnv(t)
			e.os.version, e.os.after, e.os.code, e.os.busy = tc.installed, tc.after, tc.code, tc.busy
			err := RemoveGuard(e.os, `C:\Program Files\Network Guard\netguard.exe`, func() string { return e.os.version })
			if (err == nil) != (tc.want == "") || err != nil && ReasonOf(err) != tc.want {
				t.Fatalf("hata = %v", err)
			}
			if len(e.os.runs) != tc.runs || tc.runs == 1 && e.os.runs[0][1] != "uninstall" {
				t.Fatalf("çalıştırılan = %v", e.os.runs)
			}
		})
	}
}

// Android uygulaması aynı sürümü kurmalı.
func TestGüvenlikAğıSabitleri(t *testing.T) {
	if len(Guard.SHA256) != 64 || !strings.HasSuffix(Guard.URL, "/v"+Guard.Version+"/netguard.exe") {
		t.Errorf("paket = %+v", Guard)
	}
	b, err := os.ReadFile("../../../mobile-app/android/app/src/main/kotlin/io/rcontrol/mobile/agent/GuardInstaller.kt")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(b), `const val VERSION = "`+Guard.Version+`"`) {
		t.Error("GuardInstaller.kt başka sürüm kuruyor")
	}
}
