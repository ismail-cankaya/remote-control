package server

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"os/exec"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/process"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/session"
	"remotecontrol/windows-agent/internal/sysinfo"
)

type helperCall struct {
	method string
	params string
}

type fakeHelper struct {
	mu      sync.Mutex
	calls   []helperCall
	results map[string]string
	errs    map[string]error
}

func (h *fakeHelper) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	p, _ := json.Marshal(params)
	if params == nil {
		p = []byte("{}")
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	h.calls = append(h.calls, helperCall{method, string(p)})
	if err := h.errs[method]; err != nil {
		return nil, err
	}
	if r, ok := h.results[method]; ok {
		return json.RawMessage(r), nil
	}
	return json.RawMessage("{}"), nil
}
func (h *fakeHelper) SessionID() uint32 { return 1 }
func (h *fakeHelper) UserName() string  { return "İsmail" }
func (h *fakeHelper) lastCall() helperCall {
	h.mu.Lock()
	defer h.mu.Unlock()
	if len(h.calls) == 0 {
		return helperCall{}
	}
	return h.calls[len(h.calls)-1]
}

type fakeSession struct {
	mu      sync.Mutex
	helper  session.Helper
	changes chan struct{}
}

func (f *fakeSession) Helper() session.Helper {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.helper
}
func (f *fakeSession) Changes() <-chan struct{} { return f.changes }
func (f *fakeSession) set(h session.Helper) {
	f.mu.Lock()
	f.helper = h
	f.mu.Unlock()
	f.changes <- struct{}{}
}

type pcEnv struct {
	*env
	sess    *fakeSession
	helper  *fakeHelper
	power   *power.Controller
	delays  []time.Duration
	pending []func()
	mu      sync.Mutex
}

func newPCEnv(t *testing.T, withHelper bool) *pcEnv {
	t.Helper()
	return newPCEnvWith(t, withHelper, nil)
}

// newPCEnvWith, Faz 2 bağımlılıklarına ek ayar (ör. dosya sistemi) uygular.
func newPCEnvWith(t *testing.T, withHelper bool, extra func(*ControlDeps)) *pcEnv {
	t.Helper()
	pe := &pcEnv{sess: &fakeSession{changes: make(chan struct{}, 1)}, helper: &fakeHelper{results: map[string]string{}, errs: map[string]error{}}}
	if withHelper {
		pe.sess.helper = pe.helper
	}
	pe.power = power.NewController(power.DryRunOS{Log: slog.New(slog.NewTextHandler(io.Discard, nil))}, nil, func(d time.Duration, fn func()) {
		pe.mu.Lock()
		pe.delays = append(pe.delays, d)
		pe.pending = append(pe.pending, fn)
		pe.mu.Unlock()
	})
	pe.env = newEnv(t, func(d *ControlDeps) {
		d.Power = pe.power
		d.SysInfo = sysinfo.NewCollector("Windows test")
		d.Processes = process.NewManager(nil)
		d.Session = pe.sess
		d.AllowClipboard = func() bool { return true }
		if extra != nil {
			extra(d)
		}
	})
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	go pe.control.WatchCapabilities(ctx)
	return pe
}

func (pe *pcEnv) paired() *client {
	tok := pairViaQR(pe.t, pe.env)
	c := pe.dial()
	if r := c.hello(tok); r["paired"] != true {
		pe.t.Fatalf("eşleşmedi: %v", r)
	}
	return c
}

var pcMethods = []string{
	"device.capabilities", "power.shutdown", "power.restart", "power.cancel", "power.state", "power.sleep",
	"power.hibernate", "power.logoff", "power.lock", "system.info", "process.list", "process.kill", "process.watch",
	"audio.get", "audio.set", "audio.mute", "audio.mediaKey", "input.keys", "input.send", "pointer.move", "pointer.hide",
	"media.get", "media.control", "media.art",
	"app.list", "app.icons", "app.launch", "window.list", "window.activate", "window.close",
	"clipboard.get", "clipboard.set", "clipboard.watch", "clipboard.image", "clipboard.setImage",
}

func TestNewMethodsRequirePairing(t *testing.T) {
	pe := newPCEnv(t, true)
	c := pe.dial()
	c.hello("")
	for _, m := range pcMethods {
		if e := errorOf(t, c.call(m, map[string]any{})); e.Code != protocol.CodeUnauthorized {
			t.Errorf("%s: %s", m, e.Code)
		}
	}
	if n := len(pe.helper.calls); n != 0 {
		t.Errorf("eşleşmemiş bağlantı yardımcıya ulaştı (%d çağrı)", n)
	}
}

func caps(t *testing.T, r map[string]any) (map[string]any, map[string]any) {
	t.Helper()
	c, ok1 := r["capabilities"].(map[string]any)
	s, ok2 := r["session"].(map[string]any)
	if !ok1 || !ok2 {
		t.Fatalf("biçim: %v", r)
	}
	return c, s
}

func TestCapabilitiesNoSession(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	cp, sess := caps(t, resultOf(t, c.call("device.capabilities", map[string]any{})))
	want := map[string]string{
		"power.shutdown": "available", "power.restart": "available", "power.sleep": "available",
		"power.hibernate": "unsupported", "power.logoff": "no_session", "power.lock": "no_session",
		"admin.elevation": "available", "admin.audit": "available", "lock.settings": "unsupported",
		"system.info": "available", "process.list": "available", "process.kill": "available", "process.watch": "unsupported",
		"audio.volume": "no_session", "audio.media": "no_session",
		"audio.stream": "unsupported", "input.keys": "no_session", "input.send": "no_session", "pointer.show": "no_session", "media.nowPlaying": "no_session", "app.launch": "no_session", "window.control": "no_session",
		"clipboard.read": "no_session", "clipboard.write": "no_session", "clipboard.imageRead": "no_session", "clipboard.imageWrite": "no_session",
		"notification.read": "unsupported",
		"gamepad.control":   "unsupported",
		"backup.photos":     "unsupported", "sync.folder": "unsupported", "fs.read": "unsupported", "fs.search": "unsupported", "fs.write": "unsupported", "fs.recycle": "unsupported",
		"message.chat": "unsupported", "balance.limit": "unsupported", "balance.app": "unsupported", "balance.dim": "unsupported", "balance.shared": "unsupported", "balance.extra": "unsupported", "balance.hours": "unsupported", "netguard": "unsupported", "alerts.watch": "unsupported", "admin.remote": "unsupported",
		"screen.view": "unsupported", "screen.control": "unsupported", "screen.record": "unsupported", "support.call": "unsupported", "support.video": "unsupported", "support.add": "unsupported",
	}
	for k, v := range want {
		if cp[k] != v {
			t.Errorf("%s = %v, want %s", k, cp[k], v)
		}
	}
	if len(cp) != len(want) {
		t.Errorf("yetenek sayısı %d", len(cp))
	}
	if sess["active"] != false || sess["user"] != nil {
		t.Errorf("session = %v", sess)
	}
}

func TestCapabilitiesChangedEventOnHelperChange(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	pe.sess.set(pe.helper)
	m, err := c.read(3 * time.Second)
	if err != nil {
		t.Fatal(err)
	}
	if m.Kind != protocol.KindEvent || m.Event != "device.capabilitiesChanged" {
		t.Fatalf("olay = %+v", m)
	}
	var r map[string]any
	json.Unmarshal(m.Data, &r)
	cp, sess := caps(t, r)
	if cp["power.lock"] != "available" || cp["audio.volume"] != "available" || sess["active"] != true || sess["user"] != "İsmail" {
		t.Errorf("olay verisi = %v", r)
	}
}

func TestShutdownScheduleAndState(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	r := resultOf(t, c.call("power.shutdown", map[string]any{"delaySeconds": 300, "force": false}))
	at, err := time.Parse(time.RFC3339, r["scheduledAt"].(string))
	if err != nil || time.Until(at) < 290*time.Second {
		t.Fatalf("scheduledAt = %v (%v)", r["scheduledAt"], err)
	}
	st := resultOf(t, c.call("power.state", map[string]any{}))
	p, ok := st["pending"].(map[string]any)
	if !ok || p["action"] != "shutdown" {
		t.Fatalf("state = %v", st)
	}
	if r := resultOf(t, c.call("power.cancel", map[string]any{})); r["cancelled"] != true {
		t.Errorf("cancel = %v", r)
	}
	if st := resultOf(t, c.call("power.state", map[string]any{})); st["pending"] != nil {
		t.Errorf("iptalden sonra state = %v", st)
	}
	if r := resultOf(t, c.call("power.cancel", map[string]any{})); r["cancelled"] != false {
		t.Errorf("ikinci cancel = %v", r)
	}
	resultOf(t, c.call("power.restart", map[string]any{"delaySeconds": 30}))
	if p, _ := resultOf(t, c.call("power.state", map[string]any{}))["pending"].(map[string]any); p["action"] != "restart" {
		t.Errorf("restart state = %v", p)
	}
}

func TestShutdownInvalidDelay(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	for _, p := range []map[string]any{{"delaySeconds": 601}, {"delaySeconds": -1}, {"delaySeconds": 1.5}, {"delaySeconds": "30"}, {"force": "evet"}} {
		if e := errorOf(t, c.call("power.shutdown", p)); e.Code != protocol.CodeInvalidParams {
			t.Errorf("%v: %s", p, e.Code)
		}
	}
	if pe.power.State() != nil {
		t.Error("geçersiz istek kapatma zamanladı")
	}
}

func TestHibernateUnsupportedIsUnavailable(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	if e := errorOf(t, c.call("power.hibernate", map[string]any{})); e.Code != protocol.CodeUnavailable {
		t.Errorf("hibernate = %s", e.Code)
	}
}

func TestSleepRepliesBeforeSuspend(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	resultOf(t, c.call("power.sleep", map[string]any{}))
	pe.mu.Lock()
	defer pe.mu.Unlock()
	if len(pe.delays) != 1 || pe.delays[0] != power.SuspendDelay {
		t.Fatalf("uyku zamanlaması = %v", pe.delays)
	}
}

func TestKillProtectedIsPermissionDenied(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	if e := errorOf(t, c.call("process.kill", map[string]any{"pid": 4})); e.Code != protocol.CodePermissionDenied {
		t.Errorf("pid 4: %s", e.Code)
	}
	if e := errorOf(t, c.call("process.kill", map[string]any{"pid": 4000004})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("olmayan pid: %s", e.Code)
	}
	for _, p := range []map[string]any{{}, {"pid": -5}, {"pid": "12"}} {
		if e := errorOf(t, c.call("process.kill", p)); e.Code != protocol.CodeInvalidParams {
			t.Errorf("%v: %s", p, e.Code)
		}
	}
}

func TestKillChangedProcessIsRefused(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	cmd := exec.Command("ping", "-n", "60", "127.0.0.1")
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	defer cmd.Process.Kill()
	exited := make(chan struct{})
	go func() { cmd.Wait(); close(exited) }()
	e := errorOf(t, c.call("process.kill", map[string]any{"pid": cmd.Process.Pid, "name": "notepad.exe"}))
	if e.Code != protocol.CodeInvalidParams || !strings.Contains(e.Message, "değişti") {
		t.Errorf("ad uyuşmazlığı: %s %q", e.Code, e.Message)
	}
	if e := errorOf(t, c.call("process.kill", map[string]any{"pid": cmd.Process.Pid, "name": 5})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("ad türü: %s", e.Code)
	}
	select {
	case <-exited:
		t.Fatal("süreç sonlandırılmamalıydı")
	case <-time.After(300 * time.Millisecond):
	}
}

func TestProcessListReturnsProcesses(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	r := resultOf(t, c.call("process.list", map[string]any{}))
	if ps, ok := r["processes"].([]any); !ok || len(ps) < 10 {
		t.Errorf("processes = %v", len(ps))
	}
}

func TestAudioWithoutHelperUnavailable(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	for _, m := range []string{"audio.get", "audio.set", "audio.mute", "audio.mediaKey", "input.keys", "pointer.move", "power.lock", "power.logoff",
		"media.get", "media.control", "media.art",
		"app.list", "app.icons", "app.launch", "window.list", "window.activate", "window.close", "clipboard.get", "clipboard.set", "clipboard.image", "clipboard.setImage"} {
		if e := errorOf(t, c.call(m, map[string]any{})); e.Code != protocol.CodeUnavailable {
			t.Errorf("%s: %s", m, e.Code)
		}
	}
}

func TestAudioForwardedToHelper(t *testing.T) {
	pe := newPCEnv(t, true)
	pe.helper.results["audio.set"] = `{"volume":40,"muted":false}`
	c := pe.paired()
	r := resultOf(t, c.call("audio.set", map[string]any{"volume": 40}))
	if r["volume"] != float64(40) {
		t.Errorf("sonuç = %v", r)
	}
	if lc := pe.helper.lastCall(); lc.method != "audio.set" || lc.params != `{"volume":40}` {
		t.Errorf("yardımcıya giden = %+v", lc)
	}
	pe.helper.errs["audio.mediaKey"] = &protocol.Error{Code: protocol.CodeInvalidParams, Message: "Bilinmeyen medya tuşu"}
	if e := errorOf(t, c.call("audio.mediaKey", map[string]any{"key": "x"})); e.Code != protocol.CodeInvalidParams || e.Message != "Bilinmeyen medya tuşu" {
		t.Errorf("yardımcı hatası = %+v", e)
	}
	pe.helper.errs["audio.get"] = context.DeadlineExceeded
	if e := errorOf(t, c.call("audio.get", map[string]any{})); e.Code != protocol.CodeUnavailable {
		t.Errorf("zaman aşımı = %s", e.Code)
	}
}

func TestLockAndLogoffForwarded(t *testing.T) {
	pe := newPCEnv(t, true)
	c := pe.paired()
	resultOf(t, c.call("power.lock", map[string]any{}))
	if lc := pe.helper.lastCall(); lc.method != "session.lock" {
		t.Errorf("lock → %+v", lc)
	}
	resultOf(t, c.call("power.logoff", map[string]any{"force": true}))
	if lc := pe.helper.lastCall(); lc.method != "session.logoff" || lc.params != `{"force":true}` {
		t.Errorf("logoff → %+v", lc)
	}
}

func TestSystemInfoIncludesActiveWindowFromHelper(t *testing.T) {
	pe := newPCEnv(t, true)
	pe.helper.results["session.info"] = `{"sessionId":1,"user":"İsmail","activeWindow":"Not Defteri"}`
	c := pe.paired()
	r := resultOf(t, c.call("system.info", map[string]any{}))
	if r["activeWindow"] != "Not Defteri" || r["hostname"] == "" || r["osVersion"] != "Windows test" {
		t.Errorf("system.info = %v", r)
	}
	pe2 := newPCEnv(t, false)
	c2 := pe2.paired()
	if r := resultOf(t, c2.call("system.info", map[string]any{})); r["activeWindow"] != nil {
		t.Errorf("oturumsuz activeWindow = %v", r["activeWindow"])
	}
}

func TestSlowHelperDoesNotBlockConnection(t *testing.T) {
	pe := newPCEnv(t, true)
	block := make(chan struct{})
	defer close(block)
	pe.sess.mu.Lock()
	pe.sess.helper = blockingHelper{block}
	pe.sess.mu.Unlock()
	c := pe.paired()
	// audio.get yanıtsız kalırken power.state yanıtlanmalı.
	raw, _ := protocol.Encode(protocol.Message{Kind: protocol.KindRequest, ID: 100, Method: "audio.get", Params: json.RawMessage("{}")})
	c.sendRaw(string(raw))
	if r := resultOf(t, c.call("power.state", map[string]any{})); r["pending"] != nil {
		t.Errorf("state = %v", r)
	}
}

type blockingHelper struct{ block chan struct{} }

func (b blockingHelper) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	select {
	case <-b.block:
	case <-ctx.Done():
	}
	return nil, context.Canceled
}
func (blockingHelper) SessionID() uint32 { return 1 }
func (blockingHelper) UserName() string  { return "x" }

func TestSystemInfoHasModelNull(t *testing.T) {
	pe := newPCEnv(t, false)
	c := pe.paired()
	r := resultOf(t, c.call("system.info", map[string]any{}))
	if v, ok := r["model"]; !ok || v != nil {
		t.Errorf("model = %v (var: %v), want null", v, ok)
	}
}

func TestAppsForwardedToHelper(t *testing.T) {
	pe := newPCEnv(t, true)
	pe.helper.results["app.list"] = `{"ready":true,"apps":[{"id":"steam:570","name":"Dota 2","source":"steam"}]}`
	c := pe.paired()
	if r := resultOf(t, c.call("app.list", map[string]any{"refresh": true})); r["ready"] != true || len(r["apps"].([]any)) != 1 {
		t.Errorf("liste = %v", r)
	}
	pe.helper.results["app.launch"] = `{}`
	resultOf(t, c.call("app.launch", map[string]any{"id": "steam:570"}))
	if lc := pe.helper.lastCall(); lc.method != "app.launch" || lc.params != `{"id":"steam:570"}` {
		t.Errorf("yardımcıya giden = %+v", lc)
	}
	// Yardımcının hata nedeni kumandaya ulaşır.
	pe.helper.errs["window.activate"] = &protocol.Error{Code: protocol.CodePermissionDenied, Message: "x",
		Data: json.RawMessage(`{"reason":"elevated_window"}`)}
	if e := errorOf(t, c.call("window.activate", map[string]any{"id": "1-2-3"})); e.Code != protocol.CodePermissionDenied || string(e.Data) != `{"reason":"elevated_window"}` {
		t.Errorf("hata = %+v", e)
	}
}
