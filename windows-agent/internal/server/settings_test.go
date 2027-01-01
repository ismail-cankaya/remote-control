package server

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
)

// managedEnv iki kanalı aynı ayarlarla kurar; sıkı mod ayardan okunur.
func managedEnv(t *testing.T, tweak func(*ControlDeps)) (*env, *AdminServer, *fakeSettings) {
	t.Helper()
	set := &fakeSettings{method: "password", idle: 10}
	e := newEnv(t, func(d *ControlDeps) {
		d.Authz = testAuthz(t, func(o *authz.Options) { o.Strict = set.StrictMode })
		if tweak != nil {
			tweak(d)
		}
	})
	a := NewAdminServer(AdminDeps{Token: adminToken, Pairing: e.pairing, Store: e.store, Control: e.control, ID: e.id, Port: 47800, Settings: set})
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	go a.Run(ctx)
	return e, a, set
}

func TestRemoteSettings(t *testing.T) {
	e, _, set := managedEnv(t, nil)
	c, other := e.pairedClient("telefon"), e.pairedClient("tablet")
	if r := resultOf(t, c.call("admin.settings.get", map[string]any{})); r["strictMode"] != false {
		t.Fatalf("ayarlar = %v", r)
	}
	if got := reasonOf(t, c.call("admin.settings.set", map[string]any{"allowClipboard": false})); got != "admin_required" {
		t.Fatalf("yetkisiz: %q", got)
	}
	c.elevate()
	for _, p := range []map[string]any{
		{"elevationMethod": "prompt"}, {"allowHiddenIndicator": true}, {"allowSas": true}, {"allowAudio": true}, {"allowDirectCall": true}, {"strictMode": true},
		{"AllowSas": true},                          // büyük harf farkı kaçış yolu olmasın
		{"allowClipboard": false, "allowSas": true}, // izinli ayarın yanında
	} {
		if got := reasonOf(t, c.call("admin.settings.set", p)); got != "pc_only" {
			t.Errorf("%v: %q", p, got)
		}
	}
	if set.method != "password" || set.hidden || set.sas || set.audio || set.AllowDirectCall() || set.StrictMode() || !set.AllowClipboard() {
		t.Fatal("bilgisayara özel ayar uzaktan değişti")
	}
	r := resultOf(t, c.call("admin.settings.set", map[string]any{"allowClipboard": false, "allowBluetooth": false, "elevationIdleMinutes": 30}))
	if r["allowClipboard"] != false || r["allowBluetooth"] != false || r["elevationIdleMinutes"] != float64(30) {
		t.Fatalf("ayarlar = %v", r)
	}
	var ev map[string]any
	if err := json.Unmarshal(other.waitEvent("admin.settings.changed").Data, &ev); err != nil || ev["allowClipboard"] != false {
		t.Fatalf("öteki cihaza giden olay = %v", ev)
	}
	rows, _, err := e.control.d.Authz.Audit().List(context.Background(), audit.Filter{Limit: 1})
	if err != nil || rows[0].Detail != "allowClipboard,allowBluetooth,elevationIdleMinutes" {
		t.Fatalf("günlük = %+v, %v", rows, err)
	}
}

func TestRemoteDevices(t *testing.T) {
	e, _, _ := managedEnv(t, nil)
	c, other := e.pairedClient("telefon"), e.pairedClient("tablet")
	if got := reasonOf(t, c.call("admin.devices.list", map[string]any{})); got != "admin_required" {
		t.Fatalf("yetkisiz liste: %q", got)
	}
	c.elevate()
	if r := resultOf(t, c.call("admin.devices.list", map[string]any{})); len(r["devices"].([]any)) != 2 {
		t.Fatalf("cihazlar = %v", r)
	}
	resultOf(t, c.call("admin.devices.revoke", map[string]any{"clientId": "tablet"}))
	other.expectClosed(3 * time.Second)
	c.waitEvent("admin.devices.changed")
	// Kendi eşleşmesi: önce yanıt gelir, sonra bağlantı kapanır.
	resultOf(t, c.call("admin.devices.revoke", map[string]any{"clientId": "telefon"}))
	c.expectClosed(3 * time.Second)
	if e.control.d.Authz.Active("c:telefon") || len(e.store.List()) != 0 {
		t.Fatal("kaldırılan cihazın yetkisi ya da kaydı duruyor")
	}
}

func TestStrictMode(t *testing.T) {
	sc, gp := &fakeScreen{available: true}, &fakeGamepad{}
	e, _, set := managedEnv(t, func(d *ControlDeps) { d.Screen, d.Gamepad = sc, gp })
	c := e.pairedClient("telefon")
	_ = set.SetStrictMode(true)
	for m, level := range remotePolicy {
		if level != authz.Paired {
			continue
		}
		r := c.call(m, map[string]any{})
		var d struct {
			Reason string `json:"reason"`
		}
		if r.Kind == protocol.KindError {
			_ = json.Unmarshal(r.Error.Data, &d)
		}
		if denied := d.Reason == "admin_required"; denied == strictFree[m] {
			t.Errorf("%s: reddedildi=%v", m, denied)
		}
	}
	for m := range strictFree {
		if remotePolicy[m] != authz.Paired {
			t.Errorf("%s serbest listesinde ama metot yok", m)
		}
	}
	for m := range strictLogged {
		if remotePolicy[m] != authz.Paired || strictFree[m] {
			t.Errorf("%s günlük listesinde yanlış", m)
		}
	}
	c.elevate()
	resultOf(t, c.call("screen.start", map[string]any{}))
	c.call("elevation.end", map[string]any{})
	c.waitEvent("elevation.changed")
	waitFor(t, func() bool {
		sc.mu.Lock()
		defer sc.mu.Unlock()
		return strings.Contains(strings.Join(sc.calls, ";"), "revoke admin_required")
	})
}

func TestStrictTurnedOnEndsLiveWork(t *testing.T) {
	sc := &fakeScreen{available: true}
	e, a, _ := managedEnv(t, func(d *ControlDeps) { d.Screen = sc })
	c := e.pairedClient("telefon")
	on := true
	if err := a.applySettings(settingsParams{StrictMode: &on}, false); err != nil {
		t.Fatal(err)
	}
	var ev map[string]any
	if err := json.Unmarshal(c.waitEvent("elevation.changed").Data, &ev); err != nil || ev["strict"] != true || ev["reason"] != "strict" {
		t.Fatalf("olay = %v", ev)
	}
	sc.mu.Lock()
	defer sc.mu.Unlock()
	if strings.Join(sc.calls, ";") != "revoke admin_required" {
		t.Fatalf("çağrılar = %v", sc.calls)
	}
}

func TestStrictHTTP(t *testing.T) {
	started, ended := make(chan struct{}), make(chan error, 1)
	e, _, set := managedEnv(t, func(d *ControlDeps) {
		d.Files = http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(http.StatusOK)
			if r.Method == http.MethodGet {
				return
			}
			close(started)
			_, err := io.Copy(io.Discard, r.Body)
			ended <- err
		})
	})
	c := e.pairedClient("telefon")
	do := func(method, tok string, body io.Reader) (*http.Response, error) {
		req, _ := http.NewRequest(method, e.srv.URL+"/files/x", body)
		req.Header.Set("Authorization", "Bearer "+tok)
		return pinnedClient(e.id.Fingerprint).Do(req)
	}
	status := func(tok string) int {
		t.Helper()
		res, err := do(http.MethodGet, tok, nil)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		return res.StatusCode
	}
	if got := status("jeton-telefon"); got != 200 {
		t.Fatalf("sıkı mod kapalı: %d", got)
	}
	_ = set.SetStrictMode(true)
	if got := status("jeton-telefon"); got != 403 {
		t.Fatalf("yetkisiz: %d", got)
	}
	c.elevate()
	if got := status("jeton-telefon"); got != 200 {
		t.Fatalf("yetkili: %d", got)
	}
	// Süren yükleme yetki bitince kesilir.
	pr, pw := io.Pipe()
	defer pw.Close()
	go func() {
		if res, err := do(http.MethodPut, "jeton-telefon", pr); err == nil {
			res.Body.Close()
		}
	}()
	<-started
	c.call("elevation.end", map[string]any{})
	select {
	case err := <-ended:
		if err == nil {
			t.Fatal("yükleme hatasız bitti")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("yükleme sürüyor")
	}
}

func waitFor(t *testing.T, ok func() bool) {
	t.Helper()
	for end := time.Now().Add(5 * time.Second); time.Now().Before(end); time.Sleep(5 * time.Millisecond) {
		if ok() {
			return
		}
	}
	t.Fatal("beklenen durum oluşmadı")
}
