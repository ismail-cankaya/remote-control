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
