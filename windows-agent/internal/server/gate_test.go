package server

import (
	"fmt"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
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
	if got := fmt.Sprint(acc["gate"]); got != "map[apps:[map[id:steam:1 name:Listedeki steam:1 rule:block]] mode:allow]" {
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
