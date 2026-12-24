package server

import (
	"fmt"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/balance"
)

func TestBalanceGate(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	if got := reasonOf(t, c.call("balance.gate", map[string]any{"sid": kidSID, "mode": "allow"})); got != "admin_required" {
		t.Fatalf("yetkisiz: %q", got)
	}
	c.elevate()
	resultOf(t, c.call("balance.gateApp", map[string]any{"sid": kidSID, "app": "steam:1", "rule": "block"}))
	acc, _ := ruleOf(t, resultOf(t, c.call("balance.gate", map[string]any{"sid": kidSID, "mode": "allow"})))
	if got := fmt.Sprint(acc["gate"]); got != "map[apps:[map[id:steam:1 name:Listedeki steam:1 rule:block]] mode:allow requests:[]]" {
		t.Errorf("gate = %s", got)
	}
	for _, p := range []map[string]any{{"sid": kidSID, "app": "x"}, {"sid": kidSID, "app": "x", "rule": "y"}} {
		if got := errorOf(t, c.call("balance.gateApp", p)).Code; got != "invalid_params" {
			t.Errorf("%v: %s", p, got)
		}
	}
	resultOf(t, c.call("elevation.begin", map[string]any{"account": "yonetici", "password": authz.FakePassword}))
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"yalnız izinli uygulamalar", "steam:1: engelli"} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
}

func TestBalanceNewApp(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	r := resultOf(t, c.call("balance.gate", map[string]any{"sid": kidSID, "mode": "approve"}))
	if acc, _ := ruleOf(t, r); acc["gate"].(map[string]any)["mode"] != "approve" {
		t.Fatalf("gate %v", acc["gate"])
	}
	e.control.BalanceEvent(balance.Event{Kind: balance.EventAsk, Ask: 7, Account: `PC\cocuk`, App: "Oyun", NewApp: true})
	if got := fmt.Sprint(al.asks); got != "[7:cocuk:Oyun:izin]" {
		t.Errorf("bildirim %s", got)
	}
	if got := reasonOf(t, c.call("balance.appAnswer", map[string]any{"sid": kidSID, "request": 7, "allow": true})); got != "answered" {
		t.Errorf("olmayan istek: %q", got)
	}
	if got := errorOf(t, c.call("balance.appAnswer", map[string]any{"sid": kidSID, "request": 7})).Code; got != "invalid_params" {
		t.Errorf("allow yok: %s", got)
	}
}

func TestBalanceCategory(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	r := resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "app": "cat:game", "minutes": 30, "action": "warn"}))
	_, rule := ruleOf(t, r)
	if rule["category"] != "game" || rule["app"].(map[string]any)["name"] != "Oyunlar" {
		t.Errorf("kural %v", rule)
	}
	r = resultOf(t, c.call("balance.category", map[string]any{"app": "start:sahte", "category": "chat"}))
	if got := fmt.Sprint(r["categories"]); got != "[map[category:chat id:start:sahte name:Listedeki start:sahte]]" {
		t.Errorf("categories %s", got)
	}
	if got := errorOf(t, c.call("balance.category", map[string]any{"app": "start:sahte"})).Code; got != "invalid_params" {
		t.Errorf("category yok: %s", got)
	}
}
