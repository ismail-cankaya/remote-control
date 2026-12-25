//go:build windows

package helper

import (
	"context"
	"os"
	"testing"
	"time"
)

func TestIndicatorNoteText(t *testing.T) {
	for _, c := range []struct {
		n    indicatorNote
		want string
	}{
		{indicatorNote{screen: true, screenViewer: "A"}, "● Ekranınız uzaktan izleniyor — A"},
		{indicatorNote{screen: true}, "● Ekranınız uzaktan izleniyor"},
		{indicatorNote{screen: true, recording: true, screenViewer: "A"}, "● Ekranınız KAYDEDİLİYOR — A"},
		{indicatorNote{audio: true, audioViewer: "A"}, "● Bilgisayarın sesi dinleniyor — A"},
		{indicatorNote{screen: true, audio: true, screenViewer: "A", audioViewer: "A"}, "● Ekranınız izleniyor, ses dinleniyor — A"},
		{indicatorNote{screen: true, audio: true, screenViewer: "A", audioViewer: "B"}, "● Ekranınız uzaktan izleniyor, ses dinleniyor"},
	} {
		if got := c.n.text(); got != c.want {
			t.Errorf("%+v: %q", c.n, got)
		}
	}
}

// Gerçek ses aygıtı ister; RC_AUDIO_TEST=1 ile çalışır. Ses kaydedilmez, yalnız bayt sayılır.
func TestCaptureLoopbackReal(t *testing.T) {
	if os.Getenv("RC_AUDIO_TEST") == "" {
		t.Skip("RC_AUDIO_TEST yok")
	}
	ctx, cancel := context.WithTimeout(t.Context(), 3*time.Second)
	defer cancel()
	n := 0
	err := CaptureLoopback(ctx, func(p []byte) { n += len(p) })
	t.Logf("%d bayt, %v", n, err)
	if err != context.DeadlineExceeded {
		t.Fatal(err)
	}
}

// Ekranda kısa süre nokta gösterir; RC_POINTER_TEST=1 ile çalışır.
func TestPointerWindowReal(t *testing.T) {
	if os.Getenv("RC_POINTER_TEST") == "" {
		t.Skip("RC_POINTER_TEST yok")
	}
	p := &Pointer{}
	for i := range 20 {
		if err := p.ShowPointer(0.4+float64(i)/100, 0.5); err != nil {
			t.Fatal(err)
		}
		time.Sleep(20 * time.Millisecond)
	}
	if v, _, _ := procIsWindowVisible.Call(p.hwnd); v == 0 {
		t.Fatal("görünmüyor")
	}
	if err := p.HidePointer(); err != nil {
		t.Fatal(err)
	}
	time.Sleep(100 * time.Millisecond)
	if v, _, _ := procIsWindowVisible.Call(p.hwnd); v != 0 {
		t.Fatal("gizlenmedi")
	}
}

func TestLaserPixels(t *testing.T) {
	px := laserPixels(44)
	mid := (22*44 + 22) * 4
	if px[3] != 0 || px[mid+3] < 230 || px[mid+2] < px[mid] {
		t.Fatalf("köşe %d, orta %v", px[3], px[mid:mid+4])
	}
	for i := 0; i < len(px); i += 4 {
		if px[i] > px[i+3] || px[i+1] > px[i+3] || px[i+2] > px[i+3] {
			t.Fatal("ön çarpım bozuk")
		}
	}
}
