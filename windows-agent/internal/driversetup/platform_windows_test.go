//go:build windows

package driversetup

import (
	"os"
	"path/filepath"
	"testing"
)

func TestKilitVeÇalışmaDurumu(t *testing.T) {
	if (Windows{}).Running() {
		t.Fatal("kurulum yokken çalışıyor görünüyor")
	}
	release, ok := Windows{}.Lock()
	if !ok || !(Windows{}).Running() || GuardWindows.Running() {
		t.Fatal("kilit alınamadı")
	}
	if _, ok := (Windows{}).Lock(); ok {
		t.Fatal("ikinci kilit alındı")
	}
	release()
	if (Windows{}).Running() {
		t.Fatal("kilit bırakılmadı")
	}
}

func TestİmzasızDosyaKabul(t *testing.T) {
	exe, err := os.Executable() // derlenen test programı imzasızdır
	if err != nil {
		t.Fatal(err)
	}
	if err := (Windows{}).CheckSignature(exe); err != nil {
		t.Fatalf("imzasız: %v", err)
	}
	if err := (Windows{}).CheckSignature(filepath.Join(t.TempDir(), "yok.exe")); err == nil {
		t.Fatal("olmayan dosya kabul edildi")
	}
}
