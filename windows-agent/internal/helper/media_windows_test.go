//go:build windows

package helper

import (
	"context"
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
		info, err := m.Now(t.Context())
		if errors.Is(err, ErrNoMedia) {
			t.Skip("medya oturumu yok")
		}
		if err != nil {
			t.Skipf("medya oturumları kullanılamıyor: %v", err)
		}
		_, art, artErr := m.Art()
		if artErr != nil {
			t.Errorf("kapak: %v", artErr)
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
		info, err := m.Now(t.Context())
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
		for range 160 { // oynatıcı konumu birkaç saniye geç bildirebilir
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
	do := func(a string, p time.Duration) {
		t.Helper()
		now() // hâlâ bizimki mi
		if err := m.Control(t.Context(), a, p); err != nil {
			t.Fatalf("%s: %v", a, err)
		}
	}
	do("pause", 0)
	wait("duraklatma", func(i MediaInfo) bool { return i.Status == "paused" })
	do("seek", 20*time.Second)
	// Duraklatılmış oynatıcı yeni konumu ancak oynatılınca bildirir.
	do("play", 0)
	wait("sarma ve oynatma", func(i MediaInfo) bool {
		return i.Status == "playing" && i.Position > 20*time.Second && i.Position < 30*time.Second
	})
}

func TestMediaThreadExpiredJobDoesNotRun(t *testing.T) {
	m := newMediaThread()
	defer close(m.done)
	hold := make(chan struct{})
	m.jobs <- func() { <-hold }
	ctx, cancel := context.WithTimeout(t.Context(), 20*time.Millisecond)
	defer cancel()
	ran := false
	_, err := onSession(ctx, m, func(*comObj) (int, error) { ran = true; return 1, nil })
	if !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("hata = %v", err)
	}
	close(hold)
	idle := make(chan struct{})
	m.jobs <- func() { close(idle) }
	<-idle
	if ran {
		t.Error("vazgeçilen iş sonradan çalıştı")
	}
}
