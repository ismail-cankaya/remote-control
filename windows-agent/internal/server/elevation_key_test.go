package server

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
)

// phoneKey telefonun onay anahtarıdır.
type phoneKey struct {
	*ecdsa.PrivateKey
	pub string
}

func newPhoneKey(t *testing.T) phoneKey {
	t.Helper()
	k, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	der, _ := x509.MarshalPKIXPublicKey(&k.PublicKey)
	return phoneKey{k, base64.StdEncoding.EncodeToString(der)}
}

func (k phoneKey) sign(text string) string {
	h := sha256.Sum256([]byte(text))
	sig, _ := ecdsa.SignASN1(rand.Reader, k.PrivateKey, h[:])
	return base64.StdEncoding.EncodeToString(sig)
}

func adminNonce(t *testing.T, c *client) string {
	t.Helper()
	return resultOf(t, c.call("elevation.nonce", map[string]any{}))["nonce"].(string)
}

func TestElevationKey(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c, other := e.pairedClient("telefon"), e.pairedClient("ikinci")
	k := newPhoneKey(t)
	begin := func(c *client, task, signed string) map[string]any {
		sig := k.sign("rc-elevation\n" + e.id.DeviceID + "\n" + adminNonce(t, c) + "\n" + signed)
		return map[string]any{"signature": sig, "task": task}
	}
	status := func(c *client) map[string]any { return resultOf(t, c.call("elevation.status", map[string]any{})) }
	end := func() { resultOf(t, c.call("elevation.end", map[string]any{})) }

	if st := status(c); st["key"] != false {
		t.Fatalf("anahtar yokken %v", st)
	}
	if got := reasonOf(t, c.call("elevation.begin", begin(c, "", ""))); got != "bad_signature" {
		t.Errorf("tanıtılmamış anahtar: %q", got)
	}
	c.elevate() // açık Yönetici Modu anahtarı tanıtmaya yetmez
	if got := errorOf(t, c.call("elevation.key", map[string]any{"key": k.pub})).Code; got != "invalid_params" {
		t.Errorf("parolasız tanıtma: %s", got)
	}
	if got := reasonOf(t, c.call("elevation.key", map[string]any{"key": k.pub, "password": "yanlis"})); got != "bad_password" {
		t.Errorf("yanlış parola: %q", got)
	}
	if got := errorOf(t, c.call("elevation.key", map[string]any{"key": "YWJj", "password": authz.FakePassword})).Code; got != "invalid_params" {
		t.Errorf("bozuk anahtar: %s", got)
	}
	resultOf(t, c.call("elevation.key", map[string]any{"key": k.pub, "password": authz.FakePassword}))
	end()
	if status(c)["key"] != true || status(other)["key"] != false {
		t.Fatal("anahtar yalnız onu tanıtan telefonda görünmeli")
	}

	p := begin(c, "Süreyi değiştir", "Süreyi değiştir")
	if r := resultOf(t, c.call("elevation.begin", p)); r["active"] != true {
		t.Fatalf("açılmadı %v", r)
	}
	end()
	if got := reasonOf(t, c.call("elevation.begin", p)); got != "bad_signature" {
		t.Errorf("aynı imza ikinci kez geçti: %q", got)
	}
	if got := reasonOf(t, c.call("elevation.begin", begin(c, "Başka iş", "Süreyi değiştir"))); got != "bad_signature" {
		t.Errorf("başka işin imzası geçti: %q", got)
	}
	if got := reasonOf(t, other.call("elevation.begin", begin(other, "", ""))); got != "bad_signature" {
		t.Errorf("başka telefon: %q", got)
	}

	// Sınır sonradan konur: ekrandaki hesabın parolası artık yetmez, yöneticininki bir kez sorulur.
	c.elevate()
	resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 60, "action": "dim"}))
	waitFor(t, func() bool { return status(other)["accountRequired"] == true })
	end()
	if st := status(c); st["key"] != false {
		t.Fatalf("sınırdan sonra %v", st)
	}
	if got := reasonOf(t, c.call("elevation.begin", begin(c, "", ""))); got != "bad_signature" {
		t.Errorf("sınırdan sonra eski anahtar: %q", got)
	}
	if r := resultOf(t, c.call("balance.get", map[string]any{})); r["quick"].(map[string]any)["key"] != false {
		t.Error("yetmeyen anahtar hızlı işlemde görünüyor")
	}
	if got := reasonOf(t, c.call("elevation.key", map[string]any{"key": k.pub, "password": authz.FakePassword})); got != "account_required" {
		t.Errorf("hesapsız: %q", got)
	}
	admin := map[string]any{"key": k.pub, "account": authz.FakeAdmin, "password": authz.FakePassword}
	resultOf(t, c.call("elevation.key", admin))
	resultOf(t, c.call("elevation.begin", begin(c, "", "")))
	if r := resultOf(t, c.call("balance.get", map[string]any{})); r["quick"].(map[string]any)["key"] != true {
		t.Error("yönetici anahtarı hızlı işlemde geçmiyor")
	}

	// Başka telefon ebeveyn parolası koyar: Windows yöneticisinin tanıttığı anahtar Yönetici Modu'nu
	// açar, ebeveyn parolası isteyen hızlı işlemi yapmaz.
	resultOf(t, other.call("balance.password", map[string]any{"password": parentPassword, "account": authz.FakeAdmin, "windowsPassword": authz.FakePassword}))
	if r := resultOf(t, c.call("balance.get", map[string]any{})); r["quick"].(map[string]any)["key"] != false || status(c)["key"] != true {
		t.Error("ebeveyn parolası konunca derece yanlış")
	}
	resultOf(t, c.call("elevation.key", map[string]any{"key": k.pub, "password": parentPassword}))
	if r := resultOf(t, c.call("balance.get", map[string]any{})); r["quick"].(map[string]any)["key"] != true {
		t.Error("ebeveyn anahtarı geçmiyor")
	}
	// Ebeveyn parolası değişir: eskisiyle tanıtılan anahtar düşer, değiştiren telefonunki sürer.
	k2 := newPhoneKey(t)
	resultOf(t, other.call("elevation.key", map[string]any{"key": k2.pub, "password": parentPassword}))
	resultOf(t, other.call("balance.password", map[string]any{"password": "yeni-parola", "current": parentPassword}))
	if status(c)["key"] != false || status(other)["key"] != true {
		t.Error("parola değişince anahtarlar yanlış")
	}
	resultOf(t, other.call("elevation.key", map[string]any{"key": ""})) // kaldırmak kanıt istemez
	if status(other)["key"] != false {
		t.Error("anahtar kalkmadı")
	}

	if _, ok := localPolicy["elevation.key"]; ok {
		t.Error("yerel kanalda parmak izi olmamalı")
	}
}

// Eşleşme kaldırılınca anahtar da silinir.
func TestForgetDeletesKey(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	k := newPhoneKey(t)
	resultOf(t, c.call("elevation.key", map[string]any{"key": k.pub, "password": authz.FakePassword}))
	const id = "telefon"
	if key, err := e.control.d.Parent.QuickKey(remotePrefix + id); err != nil || key == nil {
		t.Fatalf("anahtar yok: %v", err)
	}
	e.control.forgetMessages(id)
	if key, err := e.control.d.Parent.QuickKey(remotePrefix + id); err != nil || key != nil {
		t.Errorf("anahtar duruyor: %v", err)
	}
}
