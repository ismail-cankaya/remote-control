package server

import (
	"context"
	"encoding/json"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

func reasonOf(t *testing.T, m protocol.Message) string {
	t.Helper()
	var d struct {
		Reason string `json:"reason"`
	}
	_ = json.Unmarshal(errorOf(t, m).Data, &d)
	return d.Reason
}

// pairedClient kaydı doğrudan depoya yazar ve bağlanır.
func (e *env) pairedClient(id string) *client {
	e.t.Helper()
	if err := e.store.Add(store.Device{ClientID: id, Name: id, Platform: "android"}, "jeton-"+id); err != nil {
		e.t.Fatal(err)
	}
	c := e.dial()
	if r := c.hello("jeton-" + id); r["paired"] != true {
		e.t.Fatalf("hello = %v", r)
	}
	return c
}

// Listedeki her metodun karşılığı vardır; karşılığı olan ama listede olmayan metot çalışmaz.
func TestPoliciesMatchHandlers(t *testing.T) {
	e := newEnv(t, nil)
	c := e.pairedClient("telefon")
	for m, level := range remotePolicy {
		if level < authz.Paired {
			continue
		}
		if r := c.call(m, map[string]any{}); r.Kind == protocol.KindError && r.Error.Code == protocol.CodeUnknownMethod {
			t.Errorf("%s listede ama karşılığı yok", m)
		}
	}
	a := newAdminEnv(t)
	ac, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	for m := range localPolicy {
		if m == "elevation.end" {
			continue
		}
		if r := ac.call(m, map[string]any{}); r.Kind == protocol.KindError && r.Error.Code == protocol.CodeUnknownMethod {
			t.Errorf("%s yerel listede ama karşılığı yok", m)
		}
	}
	for _, m := range []string{"admin.pairing.decide", "admin.pairing.start", "elevation.grant", "fs.format"} {
		if got := errorOf(t, c.call(m, map[string]any{})).Code; got != protocol.CodeUnknownMethod {
			t.Errorf("uzaktan %s → %s", m, got)
		}
	}
	if got := errorOf(t, ac.call("fs.list", map[string]any{})).Code; got != protocol.CodeUnknownMethod {
		t.Errorf("yerel kanalda fs.list → %s", got)
	}
}

func TestLocalChangesNeedAdminMode(t *testing.T) {
	a := newAdminEnv(t)
	set := &fakeSettings{method: "password"}
	a.admin.d.Settings = set
	ac, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	other, err := a.dialAdmin(adminToken) // aynı bilgisayarda ikinci uygulama
	if err != nil {
		t.Fatal(err)
	}
	other.call("elevation.end", map[string]any{})
	for m, level := range localPolicy {
		if level != authz.Admin {
			continue
		}
		if got := reasonOf(t, other.call(m, map[string]any{"elevationMethod": "prompt"})); got != "admin_required" {
			t.Errorf("%s yetkisiz: %q", m, got)
		}
	}
	if set.method != "password" {
		t.Fatal("yetkisiz istek ayarı değiştirdi")
	}
	r := resultOf(t, ac.call("admin.settings.set", map[string]any{"elevationIdleMinutes": 30}))
	if r["elevationIdleMinutes"] != float64(30) {
		t.Fatalf("ayar = %v", r)
	}
	if got := errorOf(t, ac.call("admin.settings.set", map[string]any{"elevationIdleMinutes": 7})).Code; got != protocol.CodeInvalidParams {
		t.Fatalf("7 dakika: %s", got)
	}
	resultOf(t, other.call("admin.settings.get", map[string]any{})) // okuma serbest
	// Dil hiçbir izni değiştirmez: Yönetici Modu istemez, uzaktan değişmez (ADR-0093).
	t.Cleanup(func() { lang.Set(lang.Turkish) })
	if r := resultOf(t, other.call("admin.language.set", map[string]any{"language": "en"})); r["language"] != "en" || lang.Code() != "en" {
		t.Fatalf("dil = %v", r)
	}
	if got := errorOf(t, other.call("admin.language.set", map[string]any{"language": "de"})).Code; got != protocol.CodeInvalidParams {
		t.Fatalf("bilinmeyen dil: %s", got)
	}
	if _, ok := remotePolicy["admin.language.set"]; ok {
		t.Fatal("dil uzaktan değişebiliyor")
	}
}

func TestRemoteElevationLifecycle(t *testing.T) {
	sc := &fakeScreen{available: true}
	e := newEnv(t, func(d *ControlDeps) { d.Screen = sc })
	c, other := e.pairedClient("telefon"), e.pairedClient("local:1") // kimliği kumanda seçer
	if got := reasonOf(t, c.call("elevation.begin", map[string]any{"password": "yanlış"})); got != "bad_password" {
		t.Fatalf("yanlış parola: %q", got)
	}
	c.elevate()
	c.waitEvent("elevation.changed")
	st := resultOf(t, c.call("elevation.status", map[string]any{}))
	if st["active"] != true || st["idleSeconds"] != float64(600) || st["method"] != "password" {
		t.Fatalf("durum = %v", st)
	}
	if r := resultOf(t, other.call("elevation.status", map[string]any{})); r["active"] != false {
		t.Fatalf("yetki öteki cihaza geçti: %v", r)
	}
	if r := resultOf(t, c.call("elevation.end", map[string]any{})); r["active"] != false {
		t.Fatalf("end = %v", r)
	}
	var ev map[string]any
	if err := json.Unmarshal(c.waitEvent("elevation.changed").Data, &ev); err != nil || ev["active"] != false || ev["reason"] != "ended" {
		t.Fatalf("olay = %v", ev)
	}
	sc.mu.Lock()
	n := 0
	for _, s := range sc.calls {
		if s == "sync" {
			n++
		}
	}
	sc.mu.Unlock()
	if n != 2 {
		t.Fatalf("yayın %d kez uyduruldu, beklenen 2", n)
	}
	c.elevate()
	e.control.CloseClient("telefon") // eşleşme kaldırıldı
	if e.control.d.Authz.Active("c:telefon") {
		t.Fatal("eşleşmesi kaldırılan cihazın yetkisi sürüyor")
	}
}

// Bilgisayarda soru açıkken hiçbir kumanda tuş ya da tıklama gönderemez.
func TestPromptBlocksRemoteKeys(t *testing.T) {
	asked, answer := make(chan struct{}), make(chan struct{})
	e := newEnv(t, func(d *ControlDeps) {
		d.Authz = testAuthz(t, func(o *authz.Options) {
			o.Method = func() string { return "prompt" }
			o.Confirm = func(context.Context, string) error { close(asked); <-answer; return nil }
		})
	})
	c, other := e.pairedClient("telefon"), e.pairedClient("tablet")
	c.sendRaw(`{"id":900,"method":"elevation.begin","params":{}}`)
	select {
	case <-asked:
	case <-time.After(5 * time.Second):
		t.Fatal("soru açılmadı")
	}
	for _, m := range []string{"input.send", "input.keys"} {
		if got := reasonOf(t, other.call(m, map[string]any{"keys": []string{"Enter"}})); got != "prompting" {
			t.Errorf("%s soru sırasında: %q", m, got)
		}
	}
	close(answer)
	for {
		m, err := c.read(5 * time.Second)
		if err != nil {
			t.Fatal(err)
		}
		if m.ID == 900 {
			if resultOf(t, m)["active"] != true {
				t.Fatal("onay sonrası açılmadı")
			}
			return
		}
	}
}

func TestWithoutAuthzAdminMethodsStayClosed(t *testing.T) {
	a := newAdminEnv(t)
	a.control.d.Authz = nil
	_, err := a.admin.dispatch(context.Background(), a.admin.newLocalConn(nil), protocol.Message{Method: "admin.pairing.start"})
	if err == nil || err.code != protocol.CodePermissionDenied {
		t.Fatalf("err = %v", err)
	}
}
