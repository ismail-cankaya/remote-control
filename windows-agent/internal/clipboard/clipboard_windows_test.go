//go:build windows

package clipboard

import (
	"errors"
	"os"
	"strings"
	"testing"
	"time"
)

// Canlı testler kullanıcının panosunu değiştirir; yalnız RC_LIVE_WINDOWS=1 ile çalışır.
func live(t *testing.T) *Manager {
	if os.Getenv("RC_LIVE_WINDOWS") == "" {
		t.Skip("RC_LIVE_WINDOWS yok")
	}
	return New()
}

func TestCanlıPano(t *testing.T) {
	m := live(t)
	long := strings.Repeat("ş", MaxBytes/2)
	for _, s := range []string{"Çağrı 🙂\nikinci satır", "a", long} {
		if err := m.Set(s, false); err != nil {
			t.Fatal(err)
		}
		if c, err := m.Get(false); err != nil || c.Text != s || c.Sensitive {
			t.Fatalf("%d karakter: aynı=%v hassas=%v err=%v", len(s), c.Text == s, c.Sensitive, err)
		}
	}
	if err := m.Set("gizli", true); err != nil {
		t.Fatal(err)
	}
	if c, err := m.Get(false); err != nil || !c.Sensitive || c.Text != "" {
		t.Fatalf("izinsiz hassas = %+v, %v", c, err)
	}
	if c, err := m.Get(true); err != nil || !c.Sensitive || c.Text != "gizli" {
		t.Fatalf("izinli hassas: %v", err)
	}
	// Süresi geçen yazma panoyu değiştirmez.
	if err := (winClipboard{}).write("geç", false, time.Now()); !errors.Is(err, ErrBusy) {
		t.Fatalf("geç yazma: %v", err)
	}
	if c, _ := m.Get(true); c.Text != "gizli" {
		t.Fatal("geç yazma panoyu değiştirdi")
	}
	// Yeni içerik işareti taşımaz.
	if err := m.Set("açık", false); err != nil {
		t.Fatal(err)
	}
	if c, _ := m.Get(false); c.Sensitive || c.Text != "açık" {
		t.Fatal("eski işaret kaldı")
	}
}

func TestCanlıHassasİşaretleri(t *testing.T) {
	live(t)
	for _, tc := range []struct {
		name  string
		value byte
		want  bool
	}{{fmtExclude, 1, true}, {fmtHistory, 0, true}, {fmtCloud, 0, true}, {fmtHistory, 1, false}, {fmtCloud, 1, false}} {
		var got bool
		err := with(func() error {
			procEmptyClipboard.Call()
			if err := put(format(tc.name), []byte{tc.value, 0, 0, 0}); err != nil {
				return err
			}
			got = isSensitive()
			return nil
		})
		if err != nil || got != tc.want {
			t.Errorf("%s=%d: %v, %v", tc.name, tc.value, got, err)
		}
	}
}

func TestCanlıBoşVeMeşgul(t *testing.T) {
	m := live(t)
	if err := with(func() error { procEmptyClipboard.Call(); return nil }); err != nil {
		t.Fatal(err)
	}
	if c, err := m.Get(false); err != nil || c != (Content{}) {
		t.Fatalf("boş pano: %v", err)
	}
	held, release := make(chan struct{}), make(chan struct{})
	go with(func() error { close(held); <-release; return nil })
	<-held
	start := time.Now()
	if err := m.Set("x", false); !errors.Is(err, ErrBusy) || time.Since(start) > 2*time.Second {
		t.Fatalf("meşgul: %v (%v)", err, time.Since(start))
	}
	close(release)
	if err := m.Set("x", false); err != nil {
		t.Fatal(err)
	}
}
