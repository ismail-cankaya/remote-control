package screenhelper

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"testing"
	"time"
)

// syncBuf, eşzamanlı yazılabilen log tamponudur.
type syncBuf struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (s *syncBuf) Write(p []byte) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.Write(p)
}

func (s *syncBuf) String() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.String()
}

// failButtonInj, düğme bırakmalarında hata verir.
type failButtonInj struct{ fakeInj }

func (f *failButtonInj) Button(b string, down bool) error {
	_ = f.fakeInj.Button(b, down)
	if !down {
		return errors.New("SendInput reddetti")
	}
	return nil
}

func newDiagHelper(t *testing.T, d Deps) (*Helper, *syncBuf, context.CancelFunc, chan error) {
	t.Helper()
	buf := &syncBuf{}
	d.Capture = &fakeCapturer{}
	d.Desktops = &fakeDesktops{name: "Default"}
	d.Gate = &fakeGate{}
	if d.Injector == nil {
		d.Injector = &fakeInj{}
	}
	d.Media = &fakeMedia{}
	d.Monitors = func() ([]Monitor, error) { return testMonitors, nil }
	d.SwitchDesktop = func(string) error { return nil }
	d.Poll = 5 * time.Millisecond
	d.Log = slog.New(slog.NewTextHandler(buf, nil))
	h := New(d)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() { done <- h.Run(ctx) }()
	t.Cleanup(func() {
		cancel()
		select {
		case <-done:
		case <-time.After(3 * time.Second):
			t.Error("Run dönmedi")
		}
	})
	return h, buf, cancel, done
}

func handle(t *testing.T, h *Helper, method, params string) {
	t.Helper()
	if _, perr := h.Handle(context.Background(), method, json.RawMessage(params)); perr != nil {
		t.Fatalf("%s: %v", method, perr)
	}
}

func TestConfigureLogsDisplayDiagnostics(t *testing.T) {
	h, buf, _, _ := newDiagHelper(t, Deps{
		Diagnose: func() []string { return []string{"adapter 0 Test GPU", "output 1 dpi=144"} },
	})
	handle(t, h, "screen.configure", `{"monitor":1,"quality":"low"}`)
	out := buf.String()
	for _, want := range []string{"ekran teşhisi", "adapter 0 Test GPU", "output 1 dpi=144", `DISPLAY2`, "x=-1280"} {
		if !strings.Contains(out, want) {
			t.Errorf("logda %q yok:\n%s", want, out)
		}
	}
}

func TestButtonLogsTargetAndCursor(t *testing.T) {
	h, buf, _, _ := newDiagHelper(t, Deps{
		Cursor: func() (int, int, bool) { return -700, 500, true },
	})
	handle(t, h, "screen.configure", `{"monitor":1,"quality":"low"}`)
	handle(t, h, "screen.input", `{"t":"move","x":0.5,"y":0.5}`)
	handle(t, h, "screen.input", `{"t":"button","b":"left","down":true}`)
	eventually(t, "tıklama logu", func() bool { return strings.Contains(buf.String(), "tıklama") })
	out := buf.String()
	for _, want := range []string{"b=left", "down=true", "target=-640,512", "cursor=-700,500"} {
		if !strings.Contains(out, want) {
			t.Errorf("logda %q yok:\n%s", want, out)
		}
	}
}

func TestShutdownLogsReleaseErrors(t *testing.T) {
	h, buf, cancel, done := newDiagHelper(t, Deps{Injector: &failButtonInj{}})
	handle(t, h, "screen.configure", `{"monitor":0,"quality":"low"}`)
	handle(t, h, "screen.input", `{"t":"button","b":"left","down":true}`)
	eventually(t, "basış", func() bool { return strings.Contains(buf.String(), "tıklama") })
	cancel()
	<-done
	done <- nil // Cleanup için
	if out := buf.String(); !strings.Contains(out, "basılı tuşlar bırakılamadı") || !strings.Contains(out, "button:left") {
		t.Fatalf("bırakma hatası loglanmadı:\n%s", out)
	}
}
