package server

import (
	"io"
	"log/slog"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/balance"
	"remotecontrol/windows-agent/internal/db"
)

const (
	kidSID    = "S-1-5-21-0-1001"
	parentSID = "S-1-5-21-0-1002"
)

type fakeClockAlerts struct{ forward []bool }

func (f *fakeClockAlerts) ClockChanged(v bool) { f.forward = append(f.forward, v) }

func balanceEnv(t *testing.T) (*env, *AdminServer, *balance.Engine, *fakeClockAlerts) {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "balance.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	b, err := balance.OpenFake(d, slog.New(slog.NewTextHandler(io.Discard, nil)))
	if err != nil {
		t.Fatal(err)
	}
	al := &fakeClockAlerts{}
	e, a, _ := managedEnv(t, func(d *ControlDeps) {
		d.Balance, d.ClockAlerts = b, al
		d.Authz = testAuthz(t, func(o *authz.Options) {
			o.NeedAccount = func(string) bool { return b.AnyLimits() }
			o.Admins = authz.FakeVerifier{}
		})
	})
	b.SetHooks(e.control.BalanceEvent, e.control.BalanceChanged)
	return e, a, b, al
}

func ruleOf(t *testing.T, r map[string]any) (account, rule map[string]any) {
	t.Helper()
	for _, x := range r["accounts"].([]any) {
		if a := x.(map[string]any); a["sid"] == kidSID {
			if rules := a["rules"].([]any); len(rules) > 0 {
				rule = rules[0].(map[string]any)
			}
			return a, rule
		}
	}
	t.Fatalf("hesap yok: %v", r)
	return nil, nil
}

func TestBalanceLimit(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c, kid := e.pairedClient("telefon"), e.pairedClient("cocuk-telefonu")
	if _, rule := ruleOf(t, resultOf(t, c.call("balance.get", map[string]any{}))); rule != nil {
		t.Fatalf("ilk durum %v", rule)
	}
	save := map[string]any{"sid": kidSID, "minutes": 90, "action": "lock"}
	for _, m := range []string{"balance.save", "balance.remove", "balance.skip", "balance.align"} {
		if got := reasonOf(t, c.call(m, save)); got != "admin_required" {
			t.Errorf("%s yetkisiz: %q", m, got)
		}
	}
	c.elevate()
	kid.elevate() // sınırdan önce kendi parolasıyla açılmış
	if got := errorOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 0, "action": "lock"})).Code; got != "invalid_params" {
		t.Errorf("0 dakika: %s", got)
	}
	if got := reasonOf(t, c.call("balance.save", map[string]any{"sid": parentSID, "minutes": 5, "action": "lock"})); got != "no_other_admin" {
		t.Errorf("tek yönetici: %q", got)
	}
	a, rule := ruleOf(t, resultOf(t, c.call("balance.save", save)))
	if rule["minutes"] != 90.0 || rule["action"] != "lock" || rule["remainingSeconds"] != 5400.0 || a["zone"] != "UTC" {
		t.Fatalf("kaydedilen %v %v", a, rule)
	}
	kid.waitEvent("balance.changed")

	// Sınırlı kişi: açık yetkisi biter, kendi parolasıyla yeniden açamaz.
	waitFor(t, func() bool { return resultOf(t, kid.call("elevation.status", map[string]any{}))["active"] == false })
	if st := resultOf(t, kid.call("elevation.status", map[string]any{})); st["accountRequired"] != true {
		t.Fatalf("durum %v", st)
	}
	if got := reasonOf(t, kid.call("elevation.begin", map[string]any{"password": authz.FakePassword})); got != "account_required" {
		t.Errorf("kendi parolası: %q", got)
	}
	if got := reasonOf(t, kid.call("elevation.begin", map[string]any{"account": "cocuk", "password": authz.FakePassword})); got != "not_admin" {
		t.Errorf("yönetici olmayan: %q", got)
	}
	if got := reasonOf(t, kid.call("balance.skip", map[string]any{"sid": kidSID, "id": rule["id"], "skip": true})); got != "admin_required" {
		t.Errorf("sınırlı kişi sınırı durdurdu: %q", got)
	}
	resultOf(t, kid.call("elevation.begin", map[string]any{"account": " yonetici ", "password": authz.FakePassword}))
	resultOf(t, kid.call("elevation.end", map[string]any{}))

	// Sınırı koyan sürer: bugün uygulama, geri al, kaldır.
	if _, r := ruleOf(t, resultOf(t, c.call("balance.skip", map[string]any{"sid": kidSID, "id": rule["id"], "skip": true}))); r["skipped"] != true {
		t.Fatalf("bugün uygulama %v", r)
	}
	if got := errorOf(t, c.call("balance.skip", map[string]any{"sid": kidSID, "id": rule["id"]})).Code; got != "invalid_params" {
		t.Errorf("skip verilmedi: %s", got)
	}
	if _, r := ruleOf(t, resultOf(t, c.call("balance.remove", map[string]any{"sid": kidSID, "id": rule["id"]}))); r != nil {
		t.Fatalf("kaldırılmadı %v", r)
	}

	details := ""
	for _, x := range resultOf(t, c.call("audit.list", map[string]any{}))["entries"].([]any) {
		m := x.(map[string]any)
		if s, _ := m["detail"].(string); m["result"] == "allowed" {
			details += m["action"].(string) + "=" + s + ";"
		}
	}
	for _, want := range []string{`balance.save=TEST\cocuk: 90 dk, kilitle`, `balance.skip=TEST\cocuk: bugün uygulama`, `balance.remove=TEST\cocuk`} {
		if !strings.Contains(details, want) {
			t.Errorf("günlükte %q yok: %s", want, details)
		}
	}
}

func TestBalanceLocalChannel(t *testing.T) {
	a := newAdminEnv(t)
	ac, err := a.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	if got := reasonOf(t, ac.call("balance.get", map[string]any{})); got != "unsupported" {
		t.Errorf("sayaç yok: %q", got)
	}
	ac.call("elevation.end", map[string]any{})
	if got := reasonOf(t, ac.call("balance.save", map[string]any{"sid": kidSID, "minutes": 5, "action": "warn"})); got != "admin_required" {
		t.Errorf("yerel kanalda yetkisiz sınır: %q", got)
	}
}

func TestBalanceEvents(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	e.control.BalanceEvent(balance.Event{Kind: balance.EventClock, Jump: 26 * time.Hour})
	e.control.BalanceEvent(balance.Event{Kind: balance.EventClock, Jump: -time.Hour})
	e.control.BalanceEvent(balance.Event{Kind: balance.EventReached, Account: `TEST\cocuk`, Action: "lock"})
	if len(al.forward) != 2 || !al.forward[0] || al.forward[1] {
		t.Fatalf("telefon uyarısı %v", al.forward)
	}
	c := e.pairedClient("telefon")
	c.elevate()
	got := map[string]bool{}
	for _, x := range resultOf(t, c.call("audit.list", map[string]any{}))["entries"].([]any) {
		m := x.(map[string]any)
		s, _ := m["detail"].(string)
		got[m["action"].(string)+" "+s] = true
	}
	for _, want := range []string{"balance.clock 1560 dk ileri", "balance.clock 60 dk geri", `balance.reached TEST\cocuk, kilitle`} {
		if !got[want] {
			t.Errorf("%q yok: %v", want, got)
		}
	}
}
