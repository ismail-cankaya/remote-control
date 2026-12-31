package server

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"fmt"
	"maps"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
)

func TestBalanceQuick(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c, other := e.pairedClient("telefon"), e.pairedClient("ikinci")
	c.elevate()
	resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 60, "action": "dim"}))
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	der, _ := x509.MarshalPKIXPublicKey(&key.PublicKey)
	pub := map[string]any{"key": base64.StdEncoding.EncodeToString(der)}
	if got := errorOf(t, c.call("balance.quickKey", map[string]any{"key": "YWJj"})).Code; got != "invalid_params" {
		t.Errorf("bozuk anahtar: %s", got)
	}
	// Kendi parolasıyla açılmış yetki, yönetici parolası isteyen işin anahtarını tanıtamaz (ADR-0114).
	if r := resultOf(t, c.call("balance.quickKey", pub)); r["quick"].(map[string]any)["key"] != false {
		t.Errorf("sıradan parolanın anahtarı geçti %v", r["quick"])
	}
	c.call("elevation.end", map[string]any{})
	resultOf(t, c.call("elevation.begin", map[string]any{"account": "yonetici", "password": authz.FakePassword}))
	r := resultOf(t, c.call("balance.quickKey", pub))
	if r["quick"].(map[string]any)["key"] != true {
		t.Errorf("anahtar görünmüyor %v", r["quick"])
	}
	pause := map[string]any{"op": "pause", "sid": kidSID}
	// Yönetici Modu açıkken de her işlem kanıt ister.
	if got := errorOf(t, c.call("balance.quick", pause)).Code; got != "invalid_params" {
		t.Fatalf("kanıtsız: %s", got)
	}
	sign := func(cl *client, p map[string]any) map[string]any {
		nonce := resultOf(t, cl.call("balance.quickNonce", map[string]any{}))["nonce"].(string)
		text := fmt.Sprintf("rc-balance-quick\n%s\n%s\n%s\n%s\n%v\n%v", e.id.DeviceID, nonce, p["op"], p["sid"], or0(p["rule"]), or0(p["minutes"]))
		h := sha256.Sum256([]byte(text))
		sig, _ := ecdsa.SignASN1(rand.Reader, key, h[:])
		out := maps.Clone(p)
		out["signature"] = base64.StdEncoding.EncodeToString(sig)
		return out
	}
	paused := func(r map[string]any) any { a, _ := ruleOf(t, r); return a["paused"] }
	c.call("elevation.end", map[string]any{})
	signed := sign(c, pause)
	if r := resultOf(t, c.call("balance.quick", signed)); paused(r) != true {
		t.Fatalf("ara verilmedi %v", r)
	}
	if got := reasonOf(t, c.call("balance.quick", signed)); got != "bad_signature" {
		t.Errorf("aynı imza ikinci kez geçti: %q", got)
	}
	bad := sign(c, map[string]any{"op": "give", "sid": kidSID, "minutes": 15})
	bad["minutes"] = 60
	if got := reasonOf(t, c.call("balance.quick", bad)); got != "bad_signature" {
		t.Errorf("değiştirilmiş istek geçti: %q", got)
	}
	if got := reasonOf(t, other.call("balance.quick", sign(other, pause))); got != "bad_signature" {
		t.Errorf("anahtarı olmayan telefon: %q", got)
	}
	// Parolayla.
	pw := map[string]any{"op": "resume", "sid": kidSID, "account": "yonetici", "password": "yanlis"}
	if got := reasonOf(t, other.call("balance.quick", pw)); got != "bad_password" {
		t.Errorf("yanlış parola: %q", got)
	}
	pw["password"] = authz.FakePassword
	if r := resultOf(t, other.call("balance.quick", pw)); paused(r) != nil {
		t.Errorf("devam etmedi %v", r)
	}
	r = resultOf(t, c.call("balance.quick", sign(c, map[string]any{"op": "give", "sid": kidSID, "minutes": 30})))
	if _, rule := ruleOf(t, r); rule["extraSeconds"] != float64(1800) {
		t.Errorf("süre eklenmedi %v", rule)
	}
	for _, p := range []map[string]any{{"op": "sil", "sid": kidSID}, {"op": "give", "sid": kidSID}, {"op": "pause", "sid": "yok"}} {
		if got := errorOf(t, c.call("balance.quick", p)).Code; got != "invalid_params" {
			t.Errorf("%v: %s", p, got)
		}
	}
	if _, ok := localPolicy["balance.quick"]; ok {
		t.Error("yerel kanalda hızlı işlem olmamalı")
	}
	resultOf(t, c.call("elevation.begin", map[string]any{"account": "yonetici", "password": authz.FakePassword}))
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"ara verildi", "devam ettirildi", "30 dk verildi", "denied"} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
	if r := resultOf(t, c.call("balance.quickKey", map[string]any{"key": ""})); r["quick"].(map[string]any)["key"] != false {
		t.Error("anahtar kalkmadı")
	}
}

func or0(v any) any {
	if v == nil {
		return 0
	}
	return v
}
