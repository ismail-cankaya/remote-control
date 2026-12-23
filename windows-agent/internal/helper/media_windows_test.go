//go:build windows

package helper

import (
	"errors"
	"os"
	"testing"
	"time"
)

// Yalnız okur; ne çaldığını yazmaz.
func TestWindowsMediaReads(t *testing.T) {
	m := NewWindowsMedia()
	defer m.Close()
	for range 3 {
		info, art, err := m.Now(func(MediaInfo) bool { return true })
		if errors.Is(err, ErrNoMedia) {
			t.Skip("medya oturumu yok")
		}
		if err != nil {
			t.Skipf("medya oturumları kullanılamıyor: %v", err)
		}
		t.Logf("durum %s, süre biliniyor %v, kapak %d bayt", info.Status, info.Duration > 0, len(art))
	}
}

// RC_MEDIA_TITLE, denemenin kendi oynatıcısının parça adıdır; başka oynatıcıya dokunulmaz.
func TestWindowsMediaControlsOwnPlayer(t *testing.T) {
	want := os.Getenv("RC_MEDIA_TITLE")
	if want == "" {
		t.Skip("RC_MEDIA_TITLE verilmedi")
	}
	m := NewWindowsMedia()
	defer m.Close()
	now := func() MediaInfo {
		t.Helper()
		info, _, err := m.Now(func(MediaInfo) bool { return false })
		if err != nil {
			t.Fatal(err)
		}
		if info.Title != want {
			t.Skip("etkin oturum denemenin oynatıcısı değil")
		}
		return info
	}
	wait := func(what string, ok func(MediaInfo) bool) {
		t.Helper()
		for range 40 {
			if ok(now()) {
				return
			}
			time.Sleep(50 * time.Millisecond)
		}
		t.Fatalf("%s olmadı: %+v", what, now())
	}
	first := now()
	if first.Duration < 30*time.Second || !first.Controls.Seek || first.Artist == "" {
		t.Fatalf("eksik bilgi: %+v", first)
	}
	_, art, _ := m.Now(func(MediaInfo) bool { return true })
	if small, err := shrinkArt(art); err != nil || len(small) == 0 {
		t.Errorf("kapak okunamadı: %d bayt, %v", len(art), err)
	}
	do := func(a string, p time.Duration) {
		t.Helper()
		now() // hâlâ bizimki mi
		if err := m.Control(a, p); err != nil {
			t.Fatalf("%s: %v", a, err)
		}
	}
	do("pause", 0)
	wait("duraklatma", func(i MediaInfo) bool { return i.Status == "paused" })
	do("seek", 20*time.Second)
	wait("sarma", func(i MediaInfo) bool { return i.Position > 19*time.Second && i.Position < 22*time.Second })
	do("play", 0)
	wait("oynatma", func(i MediaInfo) bool { return i.Status == "playing" && i.Position > 20500*time.Millisecond })
}
