package server

import (
	"slices"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

// guest süreli misafiri kaydedip bağlar.
func (e *env) guest(left time.Duration) *client {
	e.t.Helper()
	until := time.Now().Add(left)
	if err := e.store.Add(store.Device{ClientID: "konuk", Name: "Konuk", Platform: "android", GuestUntil: &until}, "jeton-konuk"); err != nil {
		e.t.Fatal(err)
	}
	c := e.dial()
	if h := c.hello("jeton-konuk"); h["paired"] != true || h["guestUntil"] == nil {
		e.t.Fatalf("hello = %v", h)
	}
	return c
}

func isGuestErr(err *protocol.Error) bool {
	return err.Code == protocol.CodePermissionDenied && strings.Contains(string(err.Data), `"guest"`)
}

// Listedeki her metot denenir: yeni eklenen metot misafire kendiliğinden kapalıdır.
func TestGuestCanOnlyWatch(t *testing.T) {
	fs := &fakeScreen{available: true}
	pe := newScreenEnv(t, fs)
	c := pe.guest(time.Hour)
	for m, level := range remotePolicy {
		if level < 2 || guestMethods[m] {
			continue
		}
		if err := errorOf(t, c.call(m, map[string]any{})); !isGuestErr(err) {
			t.Errorf("%s: %+v", m, err)
		}
	}
	res := resultOf(t, c.call("device.capabilities", map[string]any{}))
	if res["guest"] != true || res["session"].(map[string]any)["user"] != nil {
		t.Fatalf("yetenekler = %v", res)
	}
	for k, v := range res["capabilities"].(map[string]any) {
		if (v == capAvailable) != (k == "screen.view") {
			t.Errorf("%s = %v", k, v)
		}
	}
	if err := errorOf(t, c.call("screen.start", map[string]any{"hideIndicator": true})); !isGuestErr(err) {
		t.Fatalf("gizli izleme = %+v", err)
	}
	resultOf(t, c.call("screen.start", map[string]any{}))
	fs.mu.Lock()
	owner := fs.owner
	fs.mu.Unlock()
	if !owner.ViewOnly() || !strings.HasPrefix(owner.Name(), "Konuk (") {
		t.Fatalf("yayın sahibi = %q", owner.Name())
	}
}

func TestGuestExpiryEndsAccess(t *testing.T) {
	fs := &fakeScreen{available: true}
	pe := newScreenEnv(t, fs)
	c := pe.guest(700 * time.Millisecond)
	resultOf(t, c.call("screen.start", map[string]any{}))
	c.expectClosed(5 * time.Second)
	fs.mu.Lock()
	ended := slices.Contains(fs.calls, "revoke "+reasonGuestExpired)
	fs.mu.Unlock()
	if !ended {
		t.Fatal("yayın bitirilmedi")
	}
	if len(pe.store.All()) != 0 {
		t.Fatal("misafirin kaydı kaldı")
	}
	if h := pe.dial().hello("jeton-konuk"); h["tokenRejected"] != true {
		t.Fatalf("süresi dolan misafir girdi: %v", h)
	}
}

func TestAdminGuestPairing(t *testing.T) {
	a := newAdminEnv(t)
	ac, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	for _, bad := range []int{0, 4, 1441} {
		if e := errorOf(t, ac.call("admin.pairing.start", map[string]any{"guestMinutes": bad})); e.Code != protocol.CodeInvalidParams {
			t.Fatalf("%d dk = %+v", bad, e)
		}
	}
	claim := func(params map[string]any) protocol.Message {
		resultOf(t, ac.call("admin.pairing.start", map[string]any{"guestMinutes": 30}))
		o, _ := a.pairing.StartGuest(30 * time.Minute) // sır QR'da; testte doğrudan alınır
		params["secret"] = o.QRSecret
		c := a.dial()
		c.hello("")
		return c.call("pairing.claim", params)
	}
	r := resultOf(t, claim(claimParams("")))
	until, err := time.Parse(time.RFC3339, r["guestUntil"].(string))
	if left := time.Until(until); err != nil || left < 29*time.Minute || left > 30*time.Minute {
		t.Fatalf("guestUntil = %v", r["guestUntil"])
	}
	devs := resultOf(t, ac.call("admin.devices.list", map[string]any{}))["devices"].([]any)
	if len(devs) != 1 || devs[0].(map[string]any)["guestUntil"] != r["guestUntil"] {
		t.Fatalf("liste = %v", devs)
	}
	// Tam eşleşmiş cihazın kimliğiyle gelen misafir onun yerine geçemez.
	if err := a.store.Add(store.Device{ClientID: phoneID, Name: "Telefonum"}, "tam"); err != nil {
		t.Fatal(err)
	}
	if e := errorOf(t, claim(claimParams(""))); !strings.Contains(string(e.Data), "already_paired") {
		t.Fatalf("hata = %+v", e)
	}
	if _, ok := a.store.FindByToken("tam"); !ok {
		t.Fatal("tam eşleşme bozuldu")
	}
}
