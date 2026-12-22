//go:build windows

package helper

import (
	"errors"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/apps"
)

func TestKatalogOlmayanAçılmaz(t *testing.T) {
	w := NewWindowsApps(slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err := w.Launch(`C:\Windows\System32\notepad.exe`); !errors.Is(err, ErrAppsNotReady) {
		t.Fatalf("taranmadan: %v", err)
	}
	for range 600 {
		if _, ready := w.Apps(false); ready {
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	if err := w.Launch(`C:\Windows\System32\notepad.exe`); !errors.Is(err, ErrAppUnknown) {
		t.Fatalf("listede olmayan yol: %v", err)
	}
}

// TestCanlıAçma Not Defteri'ni açar, listede bulur ve kapatır (bkz. winlist canlı testi).
func TestCanlıAçma(t *testing.T) {
	if os.Getenv("RC_LIVE_WINDOWS") == "" {
		t.Skip("RC_LIVE_WINDOWS yok")
	}
	w := NewWindowsApps(slog.New(slog.NewTextHandler(io.Discard, nil)))
	before, err := w.Windows()
	if err != nil {
		t.Fatal(err)
	}
	old := map[string]bool{}
	for _, x := range before {
		old[x.ID] = true
	}
	exe := filepath.Join(os.Getenv("SystemRoot"), "System32", "notepad.exe")
	if err := apps.Open(apps.App{Open: exe}); err != nil {
		t.Fatal(err)
	}
	for range 50 {
		time.Sleep(200 * time.Millisecond)
		now, _ := w.Windows()
		for _, x := range now {
			if !old[x.ID] {
				t.Logf("%+v", x)
				if err := w.CloseWindow(x.ID); err != nil {
					t.Fatal(err)
				}
				return
			}
		}
	}
	t.Fatal("açılan pencere bulunamadı")
}
