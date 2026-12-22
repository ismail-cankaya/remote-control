//go:build windows

package winlist

import (
	"errors"
	"os"
	"os/exec"
	"testing"
	"time"
)

// TestCanlıPencere gerçek pencereyle çalışır; Not Defteri açtığı için yalnız istenince:
// $env:RC_LIVE_WINDOWS="1"; go test ./internal/winlist -run Canlı -v
func TestCanlıPencere(t *testing.T) {
	if os.Getenv("RC_LIVE_WINDOWS") == "" {
		t.Skip("RC_LIVE_WINDOWS yok")
	}
	m := NewManager(noApp)
	before := map[string]bool{}
	l, err := m.List()
	if err != nil {
		t.Fatal(err)
	}
	for _, w := range l {
		t.Logf("%+v", w)
		before[w.ID] = true
	}
	cmd := exec.Command("notepad.exe")
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	var id string
	for range 50 {
		time.Sleep(200 * time.Millisecond)
		l, _ = m.List()
		for _, w := range l {
			if !before[w.ID] {
				id = w.ID
				t.Logf("yeni: %+v", w)
			}
		}
		if id != "" {
			break
		}
	}
	if id == "" {
		_ = cmd.Process.Kill()
		t.Fatal("Not Defteri listede yok")
	}
	if len(before) > 0 {
		for other := range before {
			t.Logf("başka pencereye geçiş: %v", m.Activate(other))
			break
		}
	}
	if err := m.Activate(id); err != nil {
		t.Errorf("öne getirme: %v", err)
	}
	if err := m.Close(id); err != nil {
		t.Fatal(err)
	}
	for range 50 {
		time.Sleep(100 * time.Millisecond)
		if errors.Is(m.Activate(id), ErrNotFound) {
			return
		}
	}
	t.Error("pencere kapanmadı")
}
