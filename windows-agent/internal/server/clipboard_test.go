package server

import (
	"bytes"
	"log/slog"
	"strings"
	"sync"
	"sync/atomic"
	"testing"

	"remotecontrol/windows-agent/internal/protocol"
)

type syncBuffer struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (s *syncBuffer) Write(p []byte) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.Write(p)
}
func (s *syncBuffer) String() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.String()
}

func TestClipboardForwardedAndNotLogged(t *testing.T) {
	log := &syncBuffer{}
	pe := newPCEnvWith(t, true, func(d *ControlDeps) {
		d.Log = slog.New(slog.NewTextHandler(log, &slog.HandlerOptions{Level: slog.LevelDebug}))
	})
	pe.helper.results["clipboard.get"] = `{"text":"gizli-metin","sensitive":false}`
	c := pe.paired()
	if r := resultOf(t, c.call("clipboard.get", map[string]any{})); r["text"] != "gizli-metin" {
		t.Fatalf("get = %v", r)
	}
	resultOf(t, c.call("clipboard.set", map[string]any{"text": "gizli-ş", "sensitive": true}))
	if lc := pe.helper.lastCall(); lc.method != "clipboard.set" || !strings.Contains(lc.params, "gizli-ş") || !strings.Contains(lc.params, `"sensitive":true`) {
		t.Fatalf("yardımcıya giden = %+v", lc)
	}
	before := strings.Count(log.String(), "pano aktarımı")
	for _, r := range []string{`{"empty":true}`, `{"sensitive":true}`} {
		pe.helper.mu.Lock()
		pe.helper.results["clipboard.get"] = r
		pe.helper.mu.Unlock()
		resultOf(t, c.call("clipboard.get", map[string]any{}))
	}
	if n := strings.Count(log.String(), "pano aktarımı"); n != before {
		t.Fatalf("aktarım olmadan günlük: %d → %d", before, n)
	}
	calls := len(pe.helper.calls)
	if e := errorOf(t, c.call("clipboard.set", map[string]any{"text": strings.Repeat("a", 128<<10+1)})); e.Code != protocol.CodeInvalidParams {
		t.Fatalf("büyük metin = %+v", e)
	}
	if len(pe.helper.calls) != calls {
		t.Fatal("büyük metin yardımcıya gitti")
	}
	pe.helper.errs["clipboard.set"] = &protocol.Error{Code: protocol.CodeUnavailable, Message: "x"}
	errorOf(t, c.call("clipboard.set", map[string]any{"text": "gizli-ş"}))
	if l := log.String(); strings.Contains(l, "gizli") || !strings.Contains(l, "chars=11") || !strings.Contains(l, "chars=7") {
		t.Fatalf("günlük = %s", l)
	}
}

func TestClipboardNotAllowed(t *testing.T) {
	fs := &fakeSettings{method: "password"}
	pe := newPCEnvWith(t, true, func(d *ControlDeps) { d.AllowClipboard = fs.AllowClipboard })
	admin := NewAdminServer(AdminDeps{Control: pe.control, Settings: fs, ID: pe.id})
	set := func(v string) {
		t.Helper()
		r, err := admin.dispatch(protocol.Message{Method: "admin.settings.set", Params: []byte(`{"allowClipboard":` + v + `}`)})
		if err != nil {
			t.Fatal(err)
		}
		if got := r.(map[string]any)["allowClipboard"]; got != (v == "true") {
			t.Fatalf("allowClipboard = %v", got)
		}
	}
	c := pe.paired()
	resultOf(t, c.call("clipboard.get", map[string]any{}))
	set("false")
	ev := c.waitEvent("device.capabilitiesChanged")
	if !strings.Contains(string(ev.Data), `"clipboard.read":"no_permission"`) {
		t.Fatalf("olay = %s", ev.Data)
	}
	n := len(pe.helper.calls)
	for _, m := range []string{"clipboard.get", "clipboard.set"} {
		e := errorOf(t, c.call(m, map[string]any{"text": "a"}))
		if e.Code != protocol.CodePermissionDenied || string(e.Data) != `{"reason":"clipboard_not_allowed"}` {
			t.Errorf("%s = %+v", m, e)
		}
	}
	if len(pe.helper.calls) != n {
		t.Error("izin kapalıyken yardımcı çağrıldı")
	}
	set("true")
	c.waitEvent("device.capabilitiesChanged")
	resultOf(t, c.call("clipboard.get", map[string]any{}))
}

// İzin, okuma sürerken kapatılırsa metin gönderilmez.
func TestClipboardTurnedOffDuringRead(t *testing.T) {
	var asked atomic.Int32
	pe := newPCEnvWith(t, true, func(d *ControlDeps) {
		d.AllowClipboard = func() bool { return asked.Add(1) == 1 }
	})
	pe.helper.results["clipboard.get"] = `{"text":"gizli-metin","sensitive":false}`
	c := pe.paired()
	asked.Store(0)
	if e := errorOf(t, c.call("clipboard.get", map[string]any{})); string(e.Data) != `{"reason":"clipboard_not_allowed"}` {
		t.Fatalf("hata = %+v", e)
	}
}
