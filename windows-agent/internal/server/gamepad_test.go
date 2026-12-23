package server

import (
	"context"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/gamepad"
	"remotecontrol/windows-agent/internal/protocol"
)

type fakeGamepad struct {
	mu       sync.Mutex
	owners   map[gamepad.Owner]bool
	startErr error
}

func (f *fakeGamepad) Status(context.Context, string) gamepad.Status {
	f.mu.Lock()
	defer f.mu.Unlock()
	b := "viiper"
	return gamepad.Status{Driver: "ready", Backend: &b, InUse: len(f.owners), Max: 4}
}
func (f *fakeGamepad) Start(_ context.Context, o gamepad.Owner) (gamepad.StartResult, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.startErr != nil {
		return gamepad.StartResult{}, f.startErr
	}
	f.owners[o] = true
	n := 1
	return gamepad.StartResult{GamepadID: "7", Player: &n, SDP: "v=0"}, nil
}
func (f *fakeGamepad) Answer(_ gamepad.Owner, _, sdp string) error {
	if sdp == "bozuk" {
		return gamepad.ErrBadSDP
	}
	return nil
}
func (f *fakeGamepad) Stop(o gamepad.Owner, _ string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if !f.owners[o] {
		return gamepad.ErrNotActive
	}
	delete(f.owners, o)
	return nil
}
func (f *fakeGamepad) ConnClosed(o gamepad.Owner) {
	f.mu.Lock()
	defer f.mu.Unlock()
	delete(f.owners, o)
}
func (f *fakeGamepad) RevokeClient(id, reason string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	for o := range f.owners {
		if o.ClientID() == id {
			delete(f.owners, o)
		}
	}
}

func newGamepadEnv(t *testing.T) (*pcEnv, *fakeGamepad) {
	t.Helper()
	g := &fakeGamepad{owners: map[gamepad.Owner]bool{}}
	return newPCEnvWith(t, true, func(d *ControlDeps) { d.Gamepad = g }), g
}

func inUse(g *fakeGamepad) int { return g.Status(context.Background(), "").InUse }

func TestGamepadRequiresPairing(t *testing.T) {
	pe, g := newGamepadEnv(t)
	c := pe.dial()
	c.hello("")
	for _, m := range []string{"gamepad.status", "gamepad.start", "gamepad.answer", "gamepad.stop"} {
		if e := errorOf(t, c.call(m, map[string]any{})); e.Code != protocol.CodeUnauthorized {
			t.Errorf("%s: %s", m, e.Code)
		}
	}
	if inUse(g) != 0 {
		t.Fatal("eşleşmemiş bağlantı kol açtı")
	}
}

func TestGamepadStartStop(t *testing.T) {
	pe, g := newGamepadEnv(t)
	c := pe.paired()
	caps := resultOf(t, c.call("device.capabilities", map[string]any{}))["capabilities"].(map[string]any)
	if caps["gamepad.control"] != "available" {
		t.Fatalf("yetenek %v", caps["gamepad.control"])
	}
	if st := resultOf(t, c.call("gamepad.status", map[string]any{})); st["driver"] != "ready" || st["max"] != float64(4) || st["inUse"] != float64(0) || st["problem"] != nil {
		t.Fatalf("durum %v", st)
	}
	r := resultOf(t, c.call("gamepad.start", map[string]any{}))
	if r["player"] != float64(1) || r["sdp"] == "" || inUse(g) != 1 {
		t.Fatalf("başlatma %v", r)
	}
	if e := errorOf(t, c.call("gamepad.answer", map[string]any{"sdp": "v=0"})); e.Code != protocol.CodeInvalidParams {
		t.Fatal(e)
	}
	if e := errorOf(t, c.call("gamepad.answer", map[string]any{"gamepadId": r["gamepadId"], "sdp": "bozuk"})); e.Code != protocol.CodeInvalidParams {
		t.Fatal(e)
	}
	resultOf(t, c.call("gamepad.stop", map[string]any{"gamepadId": r["gamepadId"]}))
	if inUse(g) != 0 {
		t.Fatal("kol kaldı")
	}
	if e := errorOf(t, c.call("gamepad.stop", map[string]any{"gamepadId": r["gamepadId"]})); string(e.Data) != `{"reason":"not_active"}` {
		t.Fatalf("%s", e.Data)
	}
}

func TestGamepadRemovedOnCloseAndRevoke(t *testing.T) {
	for name, end := range map[string]func(*pcEnv, *client){
		"kopma": func(_ *pcEnv, c *client) { c.c.CloseNow() },
		"iptal": func(pe *pcEnv, _ *client) { go pe.control.CloseClient(phoneID) },
	} {
		t.Run(name, func(t *testing.T) {
			pe, g := newGamepadEnv(t)
			c := pe.paired()
			resultOf(t, c.call("gamepad.start", map[string]any{}))
			end(pe, c)
			for deadline := time.Now().Add(2 * time.Second); inUse(g) != 0; time.Sleep(5 * time.Millisecond) {
				if time.Now().After(deadline) {
					t.Fatal("kol kaldı")
				}
			}
		})
	}
}

func TestGamepadErrors(t *testing.T) {
	pe, g := newGamepadEnv(t)
	c := pe.paired()
	for err, reason := range map[error]string{
		gamepad.ErrDriverMissing: "driver_missing", gamepad.ErrExposed: "exposed", gamepad.ErrNoSession: "no_session",
		gamepad.ErrLimit: "limit", context.DeadlineExceeded: "driver_error",
	} {
		g.mu.Lock()
		g.startErr = err
		g.mu.Unlock()
		if e := errorOf(t, c.call("gamepad.start", map[string]any{})); e.Code != protocol.CodeUnavailable || string(e.Data) != `{"reason":"`+reason+`"}` {
			t.Errorf("%v: %s %s", err, e.Code, e.Data)
		}
	}
	none := newPCEnvWith(t, true, nil).paired()
	if e := errorOf(t, none.call("gamepad.start", map[string]any{})); string(e.Data) != `{"reason":"unsupported"}` {
		t.Errorf("%s", e.Data)
	}
}
