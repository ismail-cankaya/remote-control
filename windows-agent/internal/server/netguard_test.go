package server

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/netguard"
	"remotecontrol/windows-agent/internal/protocol"
)

// fakeGuard sahte köprüdür: gelen isteği yazar, reply'yi döner.
type fakeGuard struct {
	mu       sync.Mutex
	info     netguard.Info
	managers map[string]bool
	calls    []string
	err      error
	refresh  int
}

func (g *fakeGuard) Info() netguard.Info { g.mu.Lock(); defer g.mu.Unlock(); return g.info }
func (g *fakeGuard) IsManager(id string) bool {
	g.mu.Lock()
	defer g.mu.Unlock()
	return g.managers[id]
}
func (g *fakeGuard) Refresh() { g.mu.Lock(); g.refresh++; g.mu.Unlock() }
func (g *fakeGuard) Call(_ context.Context, method string, from netguard.From, params any) (json.RawMessage, error) {
	g.mu.Lock()
	defer g.mu.Unlock()
	f, _ := json.Marshal(from)
	p, _ := json.Marshal(params)
	g.calls = append(g.calls, fmt.Sprintf("%s %s %s", method, f, p))
	if g.err != nil && method != "netguard.status" {
		return nil, g.err
	}
	return json.RawMessage(`{"ok":true}`), nil
}

func (g *fakeGuard) last() string { g.mu.Lock(); defer g.mu.Unlock(); return g.calls[len(g.calls)-1] }

func guardEnv(t *testing.T) (*env, *AdminServer, *fakeGuard) {
	e, a, _, _ := balanceEnvAt(t, "") // Dijital denge kurulu olmadan da çalışır
	g := &fakeGuard{info: netguard.Info{State: netguard.StateReady, Engine: "0.3.0"}, managers: map[string]bool{"telefon": true}}
	e.control.d.Netguard = g
	return e, a, g
}

var guardPass = map[string]any{"account": "yonetici", "password": authz.FakePassword}

func TestNetguardProof(t *testing.T) {
	e, _, g := guardEnv(t)
	c, other := e.pairedClient("telefon"), e.pairedClient("ikinci")
	put := map[string]any{"list": map[string]any{"seq": 3, "mode": "list", "sites": []any{map[string]any{"site": "gizli.example", "action": "block"}}}}

	r := resultOf(t, c.call("netguard.status", map[string]any{}))
	if r["state"] != "ready" || r["unlocked"] != false || r["status"].(map[string]any)["ok"] != true {
		t.Errorf("durum %v", r)
	}
	for m := range guardForward {
		if got := reasonOf(t, c.call(m, map[string]any{})); got != "proof_required" {
			t.Errorf("%s kanıtsız: %q", m, got)
		}
	}
	// Yönetici Modu tek başına yetmez.
	resultOf(t, c.call("elevation.begin", guardPass))
	if got := reasonOf(t, c.call("netguard.rules.put", put)); got != "proof_required" {
		t.Errorf("Yönetici Modu ile: %q", got)
	}
	c.call("elevation.end", map[string]any{})
	if got := reasonOf(t, c.call("netguard.unlock", map[string]any{"account": "yonetici", "password": "yanlis"})); got != "bad_password" {
		t.Errorf("yanlış parola: %q", got)
	}
	if r := resultOf(t, c.call("netguard.unlock", guardPass)); r["unlocked"] != true {
		t.Errorf("açılmadı %v", r)
	}
	resultOf(t, c.call("netguard.rules.put", put))
	if got := g.last(); !strings.HasPrefix(got, `netguard.rules.put {"id":"telefon","name":"telefon","proof":true} {"list":`) {
		t.Errorf("motora giden: %s", got)
	}
	// Kumandanın yazdığı kimliğe bakılmaz; kanıt bağlantıya aittir.
	second := e.dial()
	second.hello("jeton-telefon")
	if got := reasonOf(t, second.call("netguard.rules.get", map[string]any{})); got != "proof_required" {
		t.Errorf("öteki bağlantı: %q", got)
	}
	resultOf(t, other.call("netguard.unlock", guardPass))
	if got := reasonOf(t, other.call("netguard.rules.put", put)); got != "not_manager" {
		t.Errorf("yönetici olmayan: %q", got)
	}
	resultOf(t, c.call("netguard.lock", map[string]any{}))
	if got := reasonOf(t, c.call("netguard.rules.get", map[string]any{})); got != "proof_required" {
		t.Errorf("kilitlenince: %q", got)
	}
	resultOf(t, c.call("elevation.begin", guardPass))
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"netguard.unlock", "netguard.rules.put", "3. liste, yasaklılar kapalı, 1 site", "denied"} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
	if strings.Contains(log, "gizli.example") {
		t.Error("site adı günlüğe yazıldı")
	}
}

func TestNetguardLockout(t *testing.T) {
	e, _, _ := guardEnv(t)
	c := e.pairedClient("telefon")
	for range 5 {
		c.call("netguard.unlock", map[string]any{"account": "yonetici", "password": "yanlis"})
	}
	if got := reasonOf(t, c.call("netguard.unlock", guardPass)); got != "locked_out" {
		t.Errorf("beş yanlıştan sonra doğru parola: %q", got)
	}
}

func TestNetguardFingerprint(t *testing.T) {
	e, _, _ := guardEnv(t)
	c := e.pairedClient("telefon")
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	der, _ := x509.MarshalPKIXPublicKey(&key.PublicKey)
	pub := map[string]any{"key": base64.StdEncoding.EncodeToString(der)}
	sign := func(prefix string) map[string]any {
		nonce := resultOf(t, c.call("netguard.nonce", map[string]any{}))["nonce"].(string)
		h := sha256.Sum256([]byte(prefix + "\n" + e.id.DeviceID + "\n" + nonce))
		sig, _ := ecdsa.SignASN1(rand.Reader, key, h[:])
		return map[string]any{"signature": base64.StdEncoding.EncodeToString(sig)}
	}
	if got := reasonOf(t, c.call("netguard.key", pub)); got != "proof_required" {
		t.Errorf("parolasız anahtar: %q", got)
	}
	if got := reasonOf(t, c.call("netguard.unlock", sign("rc-netguard-unlock"))); got != "bad_signature" {
		t.Errorf("kayıtsız anahtar: %q", got)
	}
	resultOf(t, c.call("netguard.unlock", guardPass))
	if r := resultOf(t, c.call("netguard.key", pub)); r["auth"].(map[string]any)["key"] != true {
		t.Errorf("anahtar %v", r)
	}
	resultOf(t, c.call("netguard.lock", map[string]any{}))
	if got := reasonOf(t, c.call("netguard.unlock", sign("rc-balance-quick"))); got != "bad_signature" {
		t.Errorf("başka işin imzası: %q", got)
	}
	s := sign("rc-netguard-unlock")
	if r := resultOf(t, c.call("netguard.unlock", s)); r["unlocked"] != true {
		t.Errorf("parmak iziyle açılmadı %v", r)
	}
	if got := reasonOf(t, c.call("netguard.unlock", s)); got != "bad_signature" {
		t.Errorf("aynı imza ikinci kez: %q", got)
	}
}

func TestNetguardIdle(t *testing.T) {
	var g guardProof
	now := time.Now()
	if g.ok(now) {
		t.Fatal("kanıtsız açık")
	}
	g.set(now.Add(guardIdle), authz.Grant{})
	if !g.ok(now.Add(9*time.Minute)) || !g.ok(now.Add(18*time.Minute)) || g.ok(now.Add(29*time.Minute)) {
		t.Error("kullandıkça uzamalı, on dakika boşta kalınca bitmeli")
	}
}

func TestNetguardLocal(t *testing.T) {
	e, a, g := guardEnv(t)
	e.pairedClient("telefon")
	srv := httptest.NewServer(a.Handler())
	t.Cleanup(srv.Close)
	ac, err := (&adminEnv{env: e, admin: a, aurl: "ws" + strings.TrimPrefix(srv.URL, "http") + "/admin"}).dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	if got := errorOf(t, ac.call("netguard.rules.get", map[string]any{})).Code; got != protocol.CodeUnknownMethod {
		t.Errorf("cihazın başında kurallar: %s", got)
	}
	set := map[string]any{"id": "telefon", "name": "Uydurma"}
	if got := reasonOf(t, ac.call("netguard.managers.set", set)); got != "proof_required" {
		t.Errorf("parolasız yönetici: %q", got)
	}
	resultOf(t, ac.call("netguard.unlock", guardPass))
	resultOf(t, ac.call("netguard.managers.set", set))
	if got := g.last(); got != `netguard.managers.set {"local":true,"proof":true} {"id":"telefon","name":"telefon"}` {
		t.Errorf("motora giden: %s", got)
	}
	if got := errorOf(t, ac.call("netguard.managers.set", map[string]any{"id": "yok"})).Code; got != protocol.CodeInvalidParams {
		t.Errorf("eşleşmemiş cihaz: %s", got)
	}
}

func TestNetguardErrors(t *testing.T) {
	e, _, g := guardEnv(t)
	c := e.pairedClient("telefon")
	resultOf(t, c.call("netguard.unlock", guardPass))
	for _, x := range []struct {
		err          error
		code, reason string
	}{
		{netguard.ErrNoEngine, "unavailable", "guard_stopped"},
		{netguard.ErrUpdate, "unavailable", "update_required"},
		{&netguard.Error{Code: "stale", Data: map[string]any{"seq": 7}}, "conflict", "stale"},
		{&netguard.Error{Code: "forbidden"}, "permission_denied", "not_manager"},
		{&netguard.Error{Code: "invalid", Message: "x"}, "invalid_params", ""},
		{&netguard.Error{Code: "unknown_method"}, "unavailable", "update_required"},
		{&netguard.Error{Code: "başka"}, "internal", ""},
	} {
		g.mu.Lock()
		g.err = x.err
		g.mu.Unlock()
		m := c.call("netguard.rules.get", map[string]any{})
		if errorOf(t, m).Code != x.code || reasonOf(t, m) != x.reason {
			t.Errorf("%v → %+v", x.err, m.Error)
		}
	}
	for state, capability := range map[string]string{netguard.StateAbsent: "unsupported", netguard.StateStopped: "available", netguard.StateReady: "available"} {
		g.mu.Lock()
		g.info = netguard.Info{State: state}
		g.mu.Unlock()
		caps := resultOf(t, c.call("device.capabilities", map[string]any{}))["capabilities"].(map[string]any)
		if caps["netguard"] != capability {
			t.Errorf("%s: %v", state, caps["netguard"])
		}
	}
	if r := resultOf(t, c.call("netguard.status", map[string]any{})); r["manager"] != true && r["state"] != "ready" {
		t.Errorf("durmuşken yönetici: %v", r)
	}
}

// Değişiklik yalnız yöneticiye duyurulur: ötekiler kuralın ne zaman değiştiğini de öğrenmez.
func TestNetguardChangedOnlyToManager(t *testing.T) {
	e, _, _ := guardEnv(t)
	c, other := e.pairedClient("telefon"), e.pairedClient("ikinci")
	e.control.NetguardChanged([]string{"telefon"})
	c.waitEvent(eventNetguard)
	other.call("netguard.status", map[string]any{})
	for _, ev := range other.events {
		if ev.Event == eventNetguard {
			t.Error("yönetici olmayana duyuruldu")
		}
	}
}

func TestNetguardPeople(t *testing.T) {
	e, _, b, _ := balanceEnv(t)
	_ = e
	p := NetguardPeople(b)()
	if len(p.List) == 0 || !strings.HasPrefix(p.List[0].ID, "account:") {
		t.Errorf("%+v", p)
	}
}
