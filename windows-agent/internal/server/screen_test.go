package server

import (
	"context"
	"encoding/json"
	"fmt"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen"
	"remotecontrol/windows-agent/internal/screen/capture"
)

type fakeScreen struct {
	mu         sync.Mutex
	available  bool
	startErr   error
	calls      []string
	owner      screen.Owner
	closed     []screen.Owner
	sessions   int
	elevateErr error
	sasErr     error
}

func (f *fakeScreen) log(s string) {
	f.mu.Lock()
	f.calls = append(f.calls, s)
	f.mu.Unlock()
}

func (f *fakeScreen) Available() bool { return f.available }
func (f *fakeScreen) Monitors(ctx context.Context) (json.RawMessage, error) {
	f.log("monitors")
	return json.RawMessage(`{"monitors":[]}`), nil
}
func (f *fakeScreen) Start(ctx context.Context, owner screen.Owner, monitor int, q capture.Quality, hide bool) (screen.StartResult, error) {
	if hide {
		f.log("start " + string(q) + " hidden")
	} else {
		f.log("start " + string(q))
	}
	if f.startErr != nil {
		return screen.StartResult{}, f.startErr
	}
	f.mu.Lock()
	f.owner = owner
	f.mu.Unlock()
	return screen.StartResult{SDP: "v=0", Encoder: "h264_qsv", Width: 1920, Height: 1080, FPS: 30}, nil
}
func (f *fakeScreen) Answer(owner screen.Owner, sdp string) error {
	f.log("answer " + sdp)
	if sdp == "bozuk" {
		return screen.ErrBadSDP
	}
	return nil
}
func (f *fakeScreen) Configure(ctx context.Context, owner screen.Owner, monitor *int, q *capture.Quality) (screen.ConfigureResult, error) {
	f.log("configure")
	return screen.ConfigureResult{}, screen.ErrNotStreaming
}
func (f *fakeScreen) Cursor(_ context.Context, owner screen.Owner, on bool) error {
	f.log(fmt.Sprintf("cursor %v", on))
	owner.SendEvent("screen.cursor", map[string]any{"monitor": 0, "x": 0.5, "y": 0.25})
	return nil
}
func (f *fakeScreen) Elevate(ctx context.Context, owner screen.Owner, password *string) error {
	f.log("elevate")
	f.mu.Lock()
	err := f.elevateErr
	f.mu.Unlock()
	return err
}
func (f *fakeScreen) SyncElevation(context.Context) error { f.log("sync"); return nil }
func (f *fakeScreen) SendSas(owner screen.Owner) error {
	f.log("sas")
	return f.sasErr
}
func (f *fakeScreen) Record(_ screen.Owner, on bool) error {
	f.log(fmt.Sprintf("record %v", on))
	return nil
}
func (f *fakeScreen) Stop(owner screen.Owner) error {
	f.log("stop")
	owner.SendEvent("screen.stopped", map[string]string{"reason": "client"})
	return nil
}
func (f *fakeScreen) ConnClosed(owner screen.Owner) {
	f.mu.Lock()
	f.closed = append(f.closed, owner)
	f.mu.Unlock()
}
func (f *fakeScreen) Revoke(owner screen.Owner, reason string) { f.log("revoke " + reason) }
func (f *fakeScreen) SessionChanged() {
	f.mu.Lock()
	f.sessions++
	f.mu.Unlock()
}

func newScreenEnv(t *testing.T, fs *fakeScreen) *pcEnv {
	t.Helper()
	return newPCEnvWith(t, true, func(d *ControlDeps) { d.Screen = fs })
}

var screenMethods = []string{"screen.monitors", "screen.start", "screen.answer", "screen.configure", "screen.cursor", "screen.elevate", "screen.sendSas", "screen.record", "screen.stop"}

func TestUnpairedScreenStartUnauthorized(t *testing.T) {
	fs := &fakeScreen{available: true}
	pe := newScreenEnv(t, fs)
	c := pe.dial()
	c.hello("")
	for _, m := range screenMethods {
		if e := errorOf(t, c.call(m, map[string]any{})); e.Code != protocol.CodeUnauthorized {
			t.Errorf("%s: %s", m, e.Code)
		}
	}
	if len(fs.calls) != 0 {
		t.Fatalf("eşleşmemiş bağlantı yöneticiye ulaştı: %v", fs.calls)
	}
}

func TestCapabilitiesScreenUnsupportedWithoutFFmpeg(t *testing.T) {
	for _, tc := range []struct {
		fs   *fakeScreen
		want string
	}{{nil, "unsupported"}, {&fakeScreen{available: false}, "unsupported"}, {&fakeScreen{available: true}, "available"}} {
		pe := newPCEnvWith(t, true, func(d *ControlDeps) {
			if tc.fs != nil {
				d.Screen = tc.fs
			}
		})
		cp, _ := caps(t, resultOf(t, pe.paired().call("device.capabilities", map[string]any{})))
		if cp["screen.view"] != tc.want || cp["screen.control"] != tc.want {
			t.Errorf("fs=%v: screen.view=%v screen.control=%v, want %s", tc.fs, cp["screen.view"], cp["screen.control"], tc.want)
		}
	}
}

func TestScreenStartAndErrors(t *testing.T) {
	fs := &fakeScreen{available: true}
	pe := newScreenEnv(t, fs)
	c := pe.paired()
	r := resultOf(t, c.call("screen.start", map[string]any{"monitor": 0, "quality": "high"}))
	if r["sdp"] != "v=0" || r["encoder"] != "h264_qsv" || r["fps"] != float64(30) {
		t.Fatalf("sonuç = %v", r)
	}
	if e := errorOf(t, c.call("screen.start", map[string]any{"quality": "ultra"})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("geçersiz kalite: %s", e.Code)
	}
	if e := errorOf(t, c.call("screen.start", map[string]any{"monitor": -1})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("negatif monitör: %s", e.Code)
	}
	if e := errorOf(t, c.call("screen.answer", map[string]any{"sdp": "bozuk"})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("bozuk SDP: %s", e.Code)
	}
	if e := errorOf(t, c.call("screen.answer", map[string]any{})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("sdp yok: %s", e.Code)
	}
	e := errorOf(t, c.call("screen.configure", map[string]any{"quality": "low"}))
	var d map[string]any
	_ = json.Unmarshal(e.Data, &d)
	if e.Code != protocol.CodeUnavailable || d["reason"] != "not_streaming" {
		t.Errorf("configure: %s %v", e.Code, d)
	}
	if e := errorOf(t, c.call("screen.record", map[string]any{})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("active yok: %s", e.Code)
	}
	resultOf(t, c.call("screen.record", map[string]any{"active": true}))
	resultOf(t, c.call("screen.stop", map[string]any{}))
	deadline := time.Now().Add(2 * time.Second)
	for {
		found := false
		for _, ev := range c.events {
			if ev.Event == "screen.stopped" {
				found = true
			}
		}
		if found {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("screen.stopped olayı gelmedi")
		}
		if m, err := c.read(200 * time.Millisecond); err == nil && m.Kind == protocol.KindEvent {
			c.events = append(c.events, m)
		}
	}
	// Start'a verilen sahip, bağlantının adını taşır.
	if fs.owner.Name() != "Test Telefonu" {
		t.Errorf("sahip adı = %q", fs.owner.Name())
	}
}

func TestScreenErrorMapping(t *testing.T) {
	for _, tc := range []struct {
		err    error
		code   string
		reason any
	}{
		{screen.ErrBusy, protocol.CodeUnavailable, "busy"},
		{screen.ErrUnsupported, protocol.CodeUnavailable, "unsupported"},
		{screen.ErrNoEncoder, protocol.CodeInternal, nil},
		{screen.ErrNoConsole, protocol.CodeUnavailable, nil},
		{screen.ErrIndicatorNotAllowed, protocol.CodePermissionDenied, "indicator_not_allowed"},
	} {
		fs := &fakeScreen{available: true, startErr: tc.err}
		c := newScreenEnv(t, fs).paired()
		e := errorOf(t, c.call("screen.start", map[string]any{}))
		var d map[string]any
		_ = json.Unmarshal(e.Data, &d)
		if e.Code != tc.code || d["reason"] != tc.reason {
			t.Errorf("%v: %s %v", tc.err, e.Code, d)
		}
	}
}

func TestScreenConnCloseAndSessionChangeReachManager(t *testing.T) {
	fs := &fakeScreen{available: true}
	pe := newScreenEnv(t, fs)
	c := pe.paired()
	resultOf(t, c.call("screen.start", map[string]any{}))
	pe.sess.set(nil) // oturum değişti
	c.c.CloseNow()
	deadline := time.Now().Add(3 * time.Second)
	for {
		fs.mu.Lock()
		closed, sessions, owner := len(fs.closed), fs.sessions, fs.owner
		var same bool
		for _, o := range fs.closed { // eşleştirme bağlantısı da kapanmış olabilir
			same = same || o == owner
		}
		fs.mu.Unlock()
		if same && sessions >= 1 {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("closed=%d same=%v sessions=%d", closed, same, sessions)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestScreenElevateErrorMapping(t *testing.T) {
	fs := &fakeScreen{available: true}
	c := newScreenEnv(t, fs).paired()
	for _, tc := range []struct {
		err  error
		code string
		data string
	}{
		{nil, "", ""},
		{&authz.BadPasswordError{Remaining: 3}, protocol.CodePermissionDenied, `{"reason":"bad_password","remainingAttempts":3}`},
		{&authz.LockedOutError{RetryAfter: 299500 * time.Millisecond}, protocol.CodeUnavailable, `{"reason":"locked_out","retryAfter":300}`},
		{authz.ErrRejected, protocol.CodePermissionDenied, `{"reason":"rejected"}`},
		{authz.ErrPromptTimeout, protocol.CodePermissionDenied, `{"reason":"timeout"}`},
		{authz.ErrNoSession, protocol.CodeUnavailable, `{"reason":"no_session"}`},
		{screen.ErrNotStreaming, protocol.CodeUnavailable, `{"reason":"not_streaming"}`},
		{authz.ErrPasswordRequired, protocol.CodeInvalidParams, ``},
		{authz.ErrBusy, protocol.CodeUnavailable, `{"reason":"busy"}`},
	} {
		fs.mu.Lock()
		fs.elevateErr = tc.err
		fs.mu.Unlock()
		m := c.call("screen.elevate", map[string]any{"password": "x"})
		if tc.err == nil {
			resultOf(t, m)
			continue
		}
		e := errorOf(t, m)
		if e.Code != tc.code || string(e.Data) != tc.data {
			t.Errorf("%v: %s %s", tc.err, e.Code, e.Data)
		}
	}
	if e := errorOf(t, c.call("screen.elevate", map[string]any{"password": 5})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("sayı parola: %s", e.Code)
	}
}

func TestScreenStartHideIndicatorPassedThrough(t *testing.T) {
	fs := &fakeScreen{available: true}
	c := newScreenEnv(t, fs).paired()
	resultOf(t, c.call("screen.start", map[string]any{"quality": "low", "hideIndicator": true}))
	fs.mu.Lock()
	defer fs.mu.Unlock()
	if fs.calls[len(fs.calls)-1] != "start low hidden" {
		t.Fatalf("çağrılar = %v", fs.calls)
	}
}

func TestScreenSendSas(t *testing.T) {
	fs := &fakeScreen{available: true}
	c := newScreenEnv(t, fs).paired()
	if r := resultOf(t, c.call("screen.sendSas", map[string]any{})); len(r) != 0 {
		t.Fatalf("sonuç = %v", r)
	}
	for _, tc := range []struct {
		err          error
		code, reason string
	}{
		{screen.ErrSasNotAllowed, protocol.CodePermissionDenied, "sas_not_allowed"},
		{screen.ErrNotStreaming, protocol.CodeUnavailable, "not_streaming"},
	} {
		fs := &fakeScreen{available: true, sasErr: tc.err}
		e := errorOf(t, newScreenEnv(t, fs).paired().call("screen.sendSas", map[string]any{}))
		var d map[string]any
		_ = json.Unmarshal(e.Data, &d)
		if e.Code != tc.code || d["reason"] != tc.reason {
			t.Errorf("%v: %s %v", tc.err, e.Code, d)
		}
	}
}

// İmlecin yeri (ADR-0115): eşleşmiş cihaz ve misafir ister, olay ikisine de gider.
func TestScreenCursor(t *testing.T) {
	fs := &fakeScreen{available: true}
	pe := newScreenEnv(t, fs)
	c := pe.paired()
	if e := errorOf(t, c.call("screen.cursor", map[string]any{})); e.Code != protocol.CodeInvalidParams {
		t.Fatalf("active yok: %+v", e)
	}
	resultOf(t, c.call("screen.cursor", map[string]any{"active": true}))
	if !guestMethods["screen.cursor"] || !guestEvent("screen.cursor") {
		t.Fatal("misafir imleci izleyemiyor")
	}
}
