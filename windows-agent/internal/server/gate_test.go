package server

import (
	"fmt"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/digitalbalance"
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
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventAsk, Ask: 7, Account: `PC\cocuk`, App: "Oyun", NewApp: true})
	if got := fmt.Sprint(al.list()); got != "[7:cocuk:Oyun:app]" {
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
	r = resultOf(t, c.call("balance.category", map[string]any{"app": "start:baska", "category": "chat"}))
	if got := fmt.Sprint(r["categories"]); got != "[map[category:chat id:start:baska name:Listedeki start:baska]]" {
		t.Errorf("categories %s", got)
	}
	if got := errorOf(t, c.call("balance.category", map[string]any{"app": "start:baska"})).Code; got != "invalid_params" {
		t.Errorf("category yok: %s", got)
	}
}

func TestBalanceHomework(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	w := map[string]any{"days": []int{1, 2}, "from": "17:00", "to": "18:30"}
	r := resultOf(t, c.call("balance.homework", map[string]any{"sid": kidSID, "windows": []any{w}}))
	list := r["accounts"].([]any)
	got := ""
	for _, a := range list {
		if x := a.(map[string]any); x["sid"] == kidSID {
			got = fmt.Sprint(x["homework"].(map[string]any)["windows"])
		}
	}
	if got != "[map[days:[1 2] from:17:00 to:18:30]]" {
		t.Errorf("homework %s", got)
	}
	resultOf(t, c.call("balance.homework", map[string]any{"sid": kidSID, "skip": true}))
	if got := errorOf(t, c.call("balance.homework", map[string]any{"sid": kidSID})).Code; got != "invalid_params" {
		t.Errorf("boş istek: %s", got)
	}
	resultOf(t, c.call("balance.homework", map[string]any{"sid": kidSID, "windows": []any{}}))
}

// Uygulama kapatmak da sınırdır: yönetici olduğu gösterilmeden açılmış öteki yetkiler kapanır.
func TestGateEndsOtherSessions(t *testing.T) {
	for _, x := range []struct {
		method string
		params map[string]any
	}{
		{"balance.gate", map[string]any{"mode": "allow"}},
		{"balance.gateApp", map[string]any{"app": "start:sahte", "rule": "block"}},
		{"balance.homework", map[string]any{"windows": []any{map[string]any{"days": []int{1}, "from": "17:00", "to": "18:00"}}}},
	} {
		e, _, _, _ := balanceEnv(t)
		c, tablet := e.pairedClient("telefon"), e.pairedClient("tablet")
		c.elevate()
		tablet.elevate()
		x.params["sid"] = kidSID
		resultOf(t, c.call(x.method, x.params))
		if got := reasonOf(t, tablet.call("balance.align", map[string]any{"sid": kidSID})); got != "admin_required" {
			t.Errorf("%s: tabletin yetkisi sürdü (%q)", x.method, got)
		}
	}
}

func TestBalanceWeek(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	r := resultOf(t, c.call("balance.week", map[string]any{"sid": parentSID}))
	if len(r["days"].([]any)) != 7 || r["weeksBack"].(float64) < 4 {
		t.Errorf("özet %v", r)
	}
	if got := errorOf(t, c.call("balance.week", map[string]any{"sid": parentSID, "back": 99})).Code; got != "invalid_params" {
		t.Errorf("çok eski: %s", got)
	}
}

func TestBalanceBreaks(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	r := resultOf(t, c.call("balance.breaks", map[string]any{"sid": kidSID, "breaks": map[string]any{"eyes": true, "every": 45, "length": 10, "force": true}}))
	got := ""
	for _, a := range r["accounts"].([]any) {
		if x := a.(map[string]any); x["sid"] == kidSID {
			got = fmt.Sprint(x["breaks"])
		}
	}
	if got != "map[every:45 eyes:true force:true length:10]" {
		t.Errorf("breaks %s", got)
	}
	for _, bad := range []map[string]any{{"sid": kidSID}, {"sid": kidSID, "breaks": map[string]any{"every": 1, "length": 1}}} {
		if got := errorOf(t, c.call("balance.breaks", bad)).Code; got != "invalid_params" {
			t.Errorf("%v: %s", bad, got)
		}
	}
}

func TestBalanceTasks(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	task := map[string]any{"sid": kidSID, "name": "Kitap", "minutes": 20, "daily": true}
	if got := reasonOf(t, c.call("balance.taskSave", task)); got != "no_limit" {
		t.Errorf("sınır yok: %q", got)
	}
	resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 60, "action": "warn"}))
	r := resultOf(t, c.call("balance.taskSave", task))
	var id any
	for _, a := range r["accounts"].([]any) {
		if x := a.(map[string]any); x["sid"] == kidSID {
			id = x["tasks"].([]any)[0].(map[string]any)["id"]
		}
	}
	// Görevi yalnız bilgisayarın başındaki bitirdim der.
	if got := errorOf(t, c.call("balance.taskDone", map[string]any{"id": id})).Code; got == "" {
		t.Error("telefon görevi bitirdi")
	}
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventAsk, Ask: 7, Account: `PC\cocuk`, Task: "Kitap"})
	if got := fmt.Sprint(al.list()); got != "[7:cocuk:Kitap:task]" {
		t.Errorf("bildirim %s", got)
	}
	r = resultOf(t, c.call("balance.taskAnswer", map[string]any{"sid": kidSID, "id": id, "allow": true}))
	if _, rule := ruleOf(t, r); rule["extraSeconds"] != 1200.0 {
		t.Errorf("ek süre %v", rule)
	}
	resultOf(t, c.call("balance.taskRemove", map[string]any{"sid": kidSID, "id": id}))
}
