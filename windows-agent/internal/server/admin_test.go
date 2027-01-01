package server

import (
	"cmp"
	"encoding/json"
	"path/filepath"

	"context"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/automation"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/version"
)

const adminToken = "test-admin-token-0123456789abcdefghijklmnopq"

type adminEnv struct {
	*env
	admin *AdminServer
	aurl  string
}

func newAdminEnv(t *testing.T) *adminEnv {
	t.Helper()
	e := newEnv(t, nil)
	a := NewAdminServer(AdminDeps{
		Token: adminToken, Pairing: e.pairing, Store: e.store, Control: e.control, ID: e.id,
		Port: 47800, HostIP: func() (string, error) { return "192.168.1.20", nil }, Log: nil,
	})
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	go a.Run(ctx)
	srv := httptest.NewServer(a.Handler())
	t.Cleanup(srv.Close)
	return &adminEnv{env: e, admin: a, aurl: "ws" + strings.TrimPrefix(srv.URL, "http") + "/admin"}
}

func (a *adminEnv) dialAdmin(token string) (*client, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	h := http.Header{}
	if token != "" {
		h.Set("Authorization", "Bearer "+token)
	}
	c, resp, err := websocket.Dial(ctx, a.aurl, &websocket.DialOptions{HTTPHeader: h})
	if err != nil {
		if resp != nil && resp.StatusCode == http.StatusUnauthorized {
			return nil, errUnauthorized
		}
		return nil, err
	}
	a.t.Cleanup(func() { c.CloseNow() })
	return (&client{t: a.t, c: c}).elevate(), nil
}

type authErr struct{}

func (authErr) Error() string { return "401" }

var errUnauthorized = authErr{}

func (c *client) waitEvent(name string) protocol.Message {
	c.t.Helper()
	for i, ev := range c.events {
		if ev.Event == name {
			c.events = append(c.events[:i], c.events[i+1:]...)
			return ev
		}
	}
	for {
		m, err := c.read(5 * time.Second)
		if err != nil {
			c.t.Fatalf("%s olayı gelmedi: %v", name, err)
		}
		if m.Kind == protocol.KindEvent && m.Event == name {
			return m
		}
		if m.Kind == protocol.KindEvent {
			c.events = append(c.events, m)
		}
	}
}

func TestAdminRejectsMissingOrWrongToken(t *testing.T) {
	a := newAdminEnv(t)
	for _, tok := range []string{"", "yanlis"} {
		if _, err := a.dialAdmin(tok); err != errUnauthorized {
			t.Fatalf("token %q: err = %v, want 401", tok, err)
		}
	}
}

func TestAdminPairingStartReturnsValidQRUri(t *testing.T) {
	a := newAdminEnv(t)
	ac, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	r := resultOf(t, ac.call("admin.pairing.start", map[string]any{}))
	code, _ := r["code"].(string)
	if len(code) != 6 {
		t.Fatalf("code = %v", r["code"])
	}
	exp, err := time.Parse(time.RFC3339, r["expiresAt"].(string))
	if err != nil || time.Until(exp) < 4*time.Minute || !strings.HasSuffix(r["expiresAt"].(string), "Z") {
		t.Fatalf("expiresAt = %v", r["expiresAt"])
	}
	u, err := url.Parse(r["qrUri"].(string))
	if err != nil || u.Scheme != "rcontrol" || u.Host != "pair" {
		t.Fatalf("qrUri = %v", r["qrUri"])
	}
	q := u.Query()
	if q.Get("v") != "1" || q.Get("host") != "192.168.1.20" || q.Get("port") != "47800" || q.Get("id") != a.id.DeviceID ||
		q.Get("fp") != a.id.FingerprintHex() || len(q.Get("s")) != 43 || q.Get("name") != "Çalışma Masası PC" {
		t.Fatalf("qrUri alanları = %v", q)
	}
	if strings.Contains(r["qrUri"].(string), code) && !strings.Contains(q.Get("s"), code) {
		t.Fatal("QR URI 6 haneli kodu taşımamalı")
	}
	// QR sırrı gerçekten eşleştirir.
	c := a.dial()
	c.hello("")
	resultOf(t, c.call("pairing.claim", claimParams(q.Get("s"))))
	ev := ac.waitEvent("admin.pairing.completed")
	if !strings.Contains(string(ev.Data), phoneID) {
		t.Fatalf("completed = %s", ev.Data)
	}
}

func TestAdminSASPendingEventAndApprove(t *testing.T) {
	a := newAdminEnv(t)
	ac, _ := a.dialAdmin(adminToken)
	code := resultOf(t, ac.call("admin.pairing.start", map[string]any{}))["code"].(string)
	c := a.dial()
	c.hello("")
	resultOf(t, c.call("pairing.begin", map[string]any{"code": code, "clientId": phoneID, "clientName": "Test Telefonu", "platform": "android"}))
	resultOf(t, c.call("pairing.reveal", map[string]any{"nonce": b64(make([]byte, 32))}))
	ev := ac.waitEvent("admin.pairing.sasPending")
	if !strings.Contains(string(ev.Data), `"clientName":"Test Telefonu"`) || !strings.Contains(string(ev.Data), `"sas":"`) {
		t.Fatalf("sasPending = %s", ev.Data)
	}
	resultOf(t, ac.call("admin.pairing.decide", map[string]any{"approve": true}))
	r := resultOf(t, c.call("pairing.confirm", map[string]any{}))
	if len(r["token"].(string)) != 43 {
		t.Fatalf("confirm = %v", r)
	}
}

func TestAdminRejectFailsPairing(t *testing.T) {
	a := newAdminEnv(t)
	ac, _ := a.dialAdmin(adminToken)
	code := resultOf(t, ac.call("admin.pairing.start", map[string]any{}))["code"].(string)
	c := a.dial()
	c.hello("")
	resultOf(t, c.call("pairing.begin", map[string]any{"code": code, "clientId": phoneID, "clientName": "T", "platform": "android"}))
	resultOf(t, c.call("pairing.reveal", map[string]any{"nonce": b64(make([]byte, 32))}))
	ac.waitEvent("admin.pairing.sasPending")
	resultOf(t, ac.call("admin.pairing.decide", map[string]any{"approve": false}))
	errorOf(t, c.call("pairing.confirm", map[string]any{}))
	if ev := ac.waitEvent("admin.pairing.failed"); !strings.Contains(string(ev.Data), `"reason":"rejected"`) {
		t.Fatalf("failed = %s", ev.Data)
	}
}

func TestAdminDecideWithoutPendingIsInvalidParams(t *testing.T) {
	a := newAdminEnv(t)
	ac, _ := a.dialAdmin(adminToken)
	if e := errorOf(t, ac.call("admin.pairing.decide", map[string]any{"approve": true})); e.Code != protocol.CodeInvalidParams {
		t.Fatalf("code = %s", e.Code)
	}
}

func TestAdminDevicesListAndRevoke(t *testing.T) {
	a := newAdminEnv(t)
	ac, _ := a.dialAdmin(adminToken)
	tok := pairViaQR(t, a.env)
	live := a.dial()
	live.hello(tok)

	r := resultOf(t, ac.call("admin.devices.list", map[string]any{}))
	devs, _ := r["devices"].([]any)
	if len(devs) != 1 {
		t.Fatalf("devices = %v", r)
	}
	d := devs[0].(map[string]any)
	if d["clientId"] != phoneID || d["name"] != "Test Telefonu" || d["platform"] != "android" || d["pairedAt"] == "" || d["lastSeenAt"] == "" {
		t.Fatalf("cihaz = %v", d)
	}
	if _, ok := d["tokenHash"]; ok {
		t.Fatal("token özeti yönetim kanalına sızmamalı")
	}
	resultOf(t, ac.call("admin.devices.revoke", map[string]any{"clientId": phoneID}))
	live.expectClosed(3 * time.Second)
	if e := errorOf(t, ac.call("admin.devices.revoke", map[string]any{"clientId": phoneID})); e.Code != protocol.CodeInvalidParams {
		t.Fatalf("ikinci iptal: %s", e.Code)
	}
	if h := a.dial().hello(tok); h["tokenRejected"] != true {
		t.Fatalf("iptal sonrası hello = %v", h)
	}
}

func TestAdminCancel(t *testing.T) {
	a := newAdminEnv(t)
	ac, _ := a.dialAdmin(adminToken)
	resultOf(t, ac.call("admin.pairing.start", map[string]any{}))
	resultOf(t, ac.call("admin.pairing.cancel", map[string]any{}))
	c := a.dial()
	c.hello("")
	if e := errorOf(t, c.call("pairing.claim", claimParams("x"))); e.Code != protocol.CodeUnauthorized {
		t.Fatalf("code = %s", e.Code)
	}
}

func TestAdminUnknownMethod(t *testing.T) {
	a := newAdminEnv(t)
	ac, _ := a.dialAdmin(adminToken)
	if e := errorOf(t, ac.call("device.info", map[string]any{})); e.Code != protocol.CodeUnknownMethod {
		t.Fatalf("yönetim kanalında yalnız admin.*: %s", e.Code)
	}
}

func (f *fakeSettings) ElevationIdleMinutes() int { return max(f.idle, 10) }
func (f *fakeSettings) SetElevationIdleMinutes(n int) error {
	f.idle = n
	return nil
}

type fakeSettings struct {
	lang   string
	idle   int
	method string
	hidden bool
	sas    bool
	sasErr error
	noClip atomic.Bool
	audio  bool
	call   atomic.Bool
	noBT   bool
	strict atomic.Bool
}

func (f *fakeSettings) StrictMode() bool           { return f.strict.Load() }
func (f *fakeSettings) Language() string           { return cmp.Or(f.lang, "tr") }
func (f *fakeSettings) SetLanguage(l string) error { f.lang = l; return nil }

func (f *fakeSettings) SetStrictMode(v bool) error {
	f.strict.Store(v)
	return nil
}

func (f *fakeSettings) AllowBluetooth() bool { return !f.noBT }
func (f *fakeSettings) SetAllowBluetooth(v bool) error {
	f.noBT = !v
	return nil
}

func (f *fakeSettings) AllowAudio() bool { return f.audio }
func (f *fakeSettings) SetAllowAudio(v bool) error {
	f.audio = v
	return nil
}

func (f *fakeSettings) AllowDirectCall() bool { return f.call.Load() }
func (f *fakeSettings) SetAllowDirectCall(v bool) error {
	f.call.Store(v)
	return nil
}

func (f *fakeSettings) AllowClipboard() bool { return !f.noClip.Load() }
func (f *fakeSettings) SetAllowClipboard(v bool) error {
	f.noClip.Store(!v)
	return nil
}

func (f *fakeSettings) AllowSas() bool { return f.sas }
func (f *fakeSettings) SetAllowSas(v bool) error {
	if f.sasErr != nil {
		return f.sasErr
	}
	f.sas = v
	return nil
}

func (f *fakeSettings) AllowHiddenIndicator() bool { return f.hidden }
func (f *fakeSettings) SetAllowHiddenIndicator(v bool) error {
	f.hidden = v
	return nil
}

func (f *fakeSettings) ElevationMethod() string { return f.method }
func (f *fakeSettings) SetElevationMethod(m string) error {
	if m != "password" && m != "prompt" {
		return errBadMethod
	}
	f.method = m
	return nil
}

type badMethod struct{}

func (badMethod) Error() string { return "geçersiz" }

var errBadMethod = badMethod{}

func TestAdminSettingsRoundTrip(t *testing.T) {
	a := newAdminEnv(t)
	fs := &fakeSettings{method: "password"}
	a.admin.d.Settings = fs
	c, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	if r := resultOf(t, c.call("admin.settings.get", map[string]any{})); r["elevationMethod"] != "password" {
		t.Fatalf("get = %v", r)
	}
	if r := resultOf(t, c.call("admin.settings.set", map[string]any{"elevationMethod": "prompt"})); r["elevationMethod"] != "prompt" {
		t.Fatalf("set = %v", r)
	}
	if fs.method != "prompt" {
		t.Fatal("kaydedilmedi")
	}
}

// Hakkında ve Bağlantı ayarları dinlenen gerçek portu ve ajan sürümünü gösterir (Faz 9).
func TestAdminSettingsPortAndVersion(t *testing.T) {
	a := newAdminEnv(t)
	a.admin.d.Port = 51234
	a.admin.d.Settings = &fakeSettings{method: "password"}
	c, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	for _, r := range []map[string]any{
		resultOf(t, c.call("admin.settings.get", map[string]any{})),
		resultOf(t, c.call("admin.settings.set", map[string]any{"allowSas": true})),
	} {
		if r["port"] != float64(51234) || r["appVersion"] != version.Version {
			t.Errorf("yanıt = %v", r)
		}
	}
	// Port yalnız gösterilir; tek başına gönderilirse boş istektir.
	if e := errorOf(t, c.call("admin.settings.set", map[string]any{"port": 1})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("port = %s", e.Code)
	}
}

func TestAdminSettingsInvalid(t *testing.T) {
	a := newAdminEnv(t)
	a.admin.d.Settings = &fakeSettings{method: "password"}
	c, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range []map[string]any{{"elevationMethod": "pin"}, {}, {"elevationMethod": 3}, {"allowHiddenIndicator": "evet"}, {"allowSas": 1}, {"allowClipboard": "hayır"}, {"allowAudio": 1}} {
		if e := errorOf(t, c.call("admin.settings.set", p)); e.Code != protocol.CodeInvalidParams {
			t.Errorf("%v: %s", p, e.Code)
		}
	}
}

func TestAdminSettingsAllowHiddenIndicator(t *testing.T) {
	a := newAdminEnv(t)
	fs := &fakeSettings{method: "password"}
	a.admin.d.Settings = fs
	c, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	if r := resultOf(t, c.call("admin.settings.get", map[string]any{})); r["allowHiddenIndicator"] != false {
		t.Fatalf("get = %v", r)
	}
	r := resultOf(t, c.call("admin.settings.set", map[string]any{"allowHiddenIndicator": true}))
	if r["allowHiddenIndicator"] != true || r["elevationMethod"] != "password" {
		t.Fatalf("set = %v", r)
	}
	if !fs.hidden || fs.method != "password" {
		t.Fatalf("kaydedilen = %+v", fs)
	}
}

func TestAdminSettingsAllowSasAndDeviceID(t *testing.T) {
	a := newAdminEnv(t)
	fs := &fakeSettings{method: "password"}
	a.admin.d.Settings = fs
	c, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	r := resultOf(t, c.call("admin.settings.get", map[string]any{}))
	if r["allowSas"] != false || r["deviceId"] != a.id.DeviceID {
		t.Fatalf("get = %v", r)
	}
	r = resultOf(t, c.call("admin.settings.set", map[string]any{"allowSas": true}))
	if r["allowSas"] != true || !fs.sas {
		t.Fatalf("set = %v", r)
	}
	fs.sasErr = errBadMethod
	if e := errorOf(t, c.call("admin.settings.set", map[string]any{"allowSas": false})); e.Code != protocol.CodeInternal {
		t.Fatalf("hata = %s", e.Code)
	}
}

func TestAdminOtomasyonlar(t *testing.T) {
	a := newAdminEnv(t)
	c, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	if m := c.call("admin.automations.list", map[string]any{}); m.Error == nil || m.Error.Code != protocol.CodeUnavailable {
		t.Fatalf("motor yokken: %+v", m)
	}
	e, err := automation.Open(automation.Options{Path: filepath.Join(t.TempDir(), "automations.json"), Known: func(string) bool { return true }})
	if err != nil {
		t.Fatal(err)
	}
	a.admin.d.Automations = e
	rule := map[string]any{"enabled": true, "trigger": map[string]any{"kind": "left", "clientId": "c1", "minutes": 5}, "action": "lock"}
	m := c.call("admin.automations.save", map[string]any{"rule": rule})
	var got struct {
		Rules    []automation.Rule `json:"rules"`
		Presence map[string]string `json:"presence"`
	}
	if m.Error != nil || json.Unmarshal(m.Result, &got) != nil || len(got.Rules) != 1 || got.Rules[0].ID == "" || got.Presence == nil {
		t.Fatalf("kayıt: %+v %+v", m, got)
	}
	if m := c.call("admin.automations.history", map[string]any{}); m.Error != nil || string(m.Result) != `{"entries":[]}` {
		t.Fatalf("geçmiş: %+v", m)
	}
	rule["action"] = "cmd.exe"
	if m := c.call("admin.automations.save", map[string]any{"rule": rule}); m.Error == nil || m.Error.Code != protocol.CodeInvalidParams {
		t.Fatalf("geçersiz eylem: %+v", m)
	}
	if m := c.call("admin.automations.remove", map[string]any{"id": got.Rules[0].ID}); m.Error != nil || len(e.Rules()) != 0 {
		t.Fatalf("silme: %+v", m)
	}
}
