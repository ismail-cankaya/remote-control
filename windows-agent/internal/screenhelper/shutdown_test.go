package screenhelper

import (
	"context"
	"encoding/json"
	"io"
	"slices"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/screen/capture"
)

// stuckCapturer: ctx bitince de release kapanana kadar dönmez (takılan FFmpeg durdurması).
type stuckCapturer struct{ release chan struct{} }

func (s *stuckCapturer) Run(ctx context.Context, _ capture.Source, _ capture.Quality, _ string, out io.Writer, started func(string)) (string, error) {
	_, _ = out.Write([]byte{0, 0, 0, 1})
	started("h264_nvenc")
	<-ctx.Done()
	<-s.release
	return "h264_nvenc", nil
}

// Kapanışta tuşlar yakalama durmadan önce bırakılır: FFmpeg takılır da servis yardımcıyı
// öldürürse PC'de basılı tuş kalmaz.
func TestShutdownReleasesKeysBeforeStoppingCapture(t *testing.T) {
	sc := &stuckCapturer{release: make(chan struct{})}
	inj := &fakeInj{}
	h := New(Deps{
		Capture:       sc,
		Desktops:      &fakeDesktops{name: "Default"},
		Gate:          &fakeGate{},
		Injector:      inj,
		Media:         &fakeMedia{},
		Monitors:      func() ([]Monitor, error) { return testMonitors, nil },
		SwitchDesktop: func(string) error { return nil },
		Poll:          5 * time.Millisecond,
	})
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() { done <- h.Run(ctx) }()
	defer func() {
		close(sc.release)
		cancel()
		select {
		case <-done:
		case <-time.After(3 * time.Second):
			t.Error("Run dönmedi")
		}
	}()

	if _, perr := h.Handle(context.Background(), "screen.configure", json.RawMessage(`{"monitor":0,"quality":"low"}`)); perr != nil {
		t.Fatal(perr)
	}
	if _, perr := h.Handle(context.Background(), "screen.input", json.RawMessage(`{"t":"key","code":"ControlLeft","down":true}`)); perr != nil {
		t.Fatal(perr)
	}
	eventually(t, "Ctrl basıldı", func() bool { return slices.Contains(inj.snapshot(), "key 0xa2 true") })
	cancel()
	eventually(t, "yakalama takılıyken Ctrl bırakıldı", func() bool { return slices.Contains(inj.snapshot(), "key 0xa2 false") })
}
