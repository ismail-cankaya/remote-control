package server

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/parent"
	"remotecontrol/windows-agent/internal/protocol"
)

const (
	kidSID    = "S-1-5-21-0-1001"
	parentSID = "S-1-5-21-0-1002"
)

type fakeClockAlerts struct {
	mu      sync.Mutex // motorun olayları kendi sırasında gelir
	forward []bool
	asks    []string
}

func (f *fakeClockAlerts) SetAsk(id int64, account, app, what string) {
	if what != "" {
		app += ":" + what
	}
	f.add(fmt.Sprintf("%d:%s:%s", id, account, app))
}
func (f *fakeClockAlerts) add(s string) { f.mu.Lock(); f.asks = append(f.asks, s); f.mu.Unlock() }
func (f *fakeClockAlerts) list() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.asks)
}
func (f *fakeClockAlerts) ClearAsk(id int64) { f.add(fmt.Sprintf("-%d", id)) }
func (f *fakeClockAlerts) ParentAlert(what, account string, minutes int) {
	if minutes > 0 {
		account = fmt.Sprint(minutes)
	}
	f.add(what + ":" + account)
}
func (f *fakeClockAlerts) LockAlert(clients []string, what, account string) {
	f.add(fmt.Sprintf("%s:%s:%d", what, account, len(clients)))
}
func (f *fakeClockAlerts) ClockChanged(v bool) { f.forward = append(f.forward, v) }

// balanceEngine, DIGITAL_BALANCE_ENGINE ile verilen deneme motorunu (digital-balance deposundaki
// cmd/digitalbalance-testengine) başlatır ve adresini verir; verilmemişse test atlanır.
func balanceEngine(t *testing.T) string {
	t.Helper()
	exe := os.Getenv("DIGITAL_BALANCE_ENGINE")
	if exe == "" {
		t.Skip("DIGITAL_BALANCE_ENGINE verilmedi")
	}
	cmd := exec.Command(exe, "--data", t.TempDir())
	in, err := cmd.StdinPipe()
	if err != nil {
		t.Fatal(err)
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatal(err)
	}
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { in.Close(); _ = cmd.Wait() })
	addr, err := bufio.NewReader(out).ReadString('\n')
	if err != nil {
		t.Fatal("deneme motoru açılmadı:", err)
	}
	return strings.TrimSpace(addr)
}

type testLimits struct{ b **digitalbalance.Bridge }

func (l testLimits) Limited(sid string) bool { return (*l.b).Limited(sid) }
func (l testLimits) Shared(sid string) bool  { return (*l.b).Shared(sid) }
func (l testLimits) NeedsOpener() bool       { return (*l.b).AnyShared() || (*l.b).ShutdownLock() }
func (l testLimits) Name(sid string) string  { return (*l.b).Name(sid) }

// testParent sahte bilgisayarın parola hizmetidir.
func testParent(t *testing.T, try func(string, func() error) error, b **digitalbalance.Bridge) *parent.Service {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "parent.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	p, err := parent.Open(parent.Options{DB: d, Try: try, Limits: testLimits{b},
		Changed: func() { (*b).Refresh() },
		Accounts: func() ([]parent.Account, error) {
			return []parent.Account{{SID: kidSID, Name: `TEST\cocuk`}, {SID: parentSID, Name: `TEST\yonetici`, Admin: true}}, nil
		},
		Windows: func(account, password string) (string, error) {
			account = strings.TrimPrefix(account, `TEST\`)
			if password == "" || account == "cocuk" && password == authz.FakePassword {
				return "", authz.ErrNotAdmin
			}
			return authz.FakeVerifier{}.VerifyAdmin(account, password)
		}})
	if err != nil {
		t.Fatal(err)
	}
	return p
}

// newTestBridge addr'deki motorun köprüsüdür; boşsa motor kurulu değildir.
func newTestBridge(t *testing.T, addr string, p func() *parent.Service, event func(digitalbalance.Event), changed func()) *digitalbalance.Bridge {
	t.Helper()
	moved := false
	return digitalbalance.New(digitalbalance.Options{
		Installed: func() bool { return addr != "" },
		Dial: func(ctx context.Context) (io.ReadWriteCloser, error) {
			if addr == "" {
				return nil, digitalbalance.ErrNoEngine
			}
			var d net.Dialer
			return d.DialContext(ctx, "tcp", addr)
		},
		Host: func() digitalbalance.Host {
			st := p().State()
			return digitalbalance.Host{ParentSet: st.Set, Opener: st.Account, Revision: st.Revision, Language: "tr"}
		},
		Moved:    func() (bool, error) { return moved, nil },
		SetMoved: func() error { moved = true; return nil },
		Export:   func() (any, error) { return struct{}{}, nil },
		Old:      func() digitalbalance.Accounts { return digitalbalance.Accounts{} },
		Verify:   func(k, pw string) *digitalbalance.Error { return VerifyScreen(p())(k, pw) },
		Event:    event, Changed: changed, StateChanged: changed,
		File: filepath.Join(t.TempDir(), "accounts.json"),
	})
}

// balanceEnv sunucuyu gerçek motorla kurar.
func balanceEnv(t *testing.T) (*env, *AdminServer, *digitalbalance.Bridge, *fakeClockAlerts) {
	t.Helper()
	return balanceEnvAt(t, balanceEngine(t))
}

// balanceEnvAt addr'deki motorla kurar; boşsa Dijital denge kurulu değildir.
func balanceEnvAt(t *testing.T, addr string) (*env, *AdminServer, *digitalbalance.Bridge, *fakeClockAlerts) {
	t.Helper()
	var az *authz.Manager
	var b *digitalbalance.Bridge
	p := testParent(t, func(key string, f func() error) error { return az.Try(key, f) }, &b)
	var control atomic.Pointer[ControlServer]
	b = newTestBridge(t, addr, func() *parent.Service { return p },
		func(e digitalbalance.Event) { control.Load().BalanceEvent(e) }, func() { control.Load().BalanceChanged() })
	al := &fakeClockAlerts{}
	e, a, _ := managedEnv(t, func(d *ControlDeps) {
		d.Balance, d.Parent, d.ClockAlerts = b, p, al
		az = testAuthz(t, func(o *authz.Options) {
			o.NeedAccount = func(string) bool { return b.AnyLimits() }
			o.Notice = func(u string) authz.Notice {
				return authz.Notice{User: u, UserLimited: true, Limited: []string{"cocuk"}, Admins: []string{authz.FakeAdmin}}
			}
			o.Admins = authz.FakeVerifier{}
			o.Parent, o.ParentSet = p.Check, p.Set
			o.Key = p.KeyGrant
		})
		d.Authz = az
	})
	control.Store(e.control)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { defer close(done); b.Run(ctx) }()
	t.Cleanup(func() { cancel(); <-done })
	if addr != "" {
		waitFor(t, func() bool { return b.Info().State == digitalbalance.StateReady })
	}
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
	if rule["minutes"] != 90.0 || rule["action"] != "lock" || rule["remainingSeconds"].(float64) < 5340 || a["zone"] != "UTC" {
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

// Uygulama listesi yardımcıdan gelir, Yönetici Modu istemez.
func TestBalanceApps(t *testing.T) {
	e, _, b, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	if got := errorOf(t, c.call("balance.apps", map[string]any{})).Code; got != "unavailable" {
		t.Errorf("oturum yokken %s", got)
	}
	pe := newPCEnvWith(t, true, func(d *ControlDeps) { d.Balance, d.Parent = b, e.control.d.Parent })
	pe.helper.results["app.list"] = `{"apps":[{"id":"steam:42","name":"Oyun","source":"steam"}],"ready":true}`
	r := resultOf(t, pe.paired().call("balance.apps", map[string]any{}))
	if len(r["apps"].([]any)) != 1 || r["ready"] != true {
		t.Fatalf("%v", r)
	}
}

// Uygulama sınırı: listeden seçme, ayrı kural, günlükte adı.
func TestBalanceAppLimit(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	save := func(m map[string]any) []any {
		m["sid"], m["action"] = kidSID, "lock"
		a, _ := ruleOf(t, resultOf(t, c.call("balance.save", m)))
		if _, ok := a["apps"].([]any); !ok {
			t.Fatalf("uygulama listesi yok: %v", a)
		}
		return a["rules"].([]any)
	}
	save(map[string]any{"minutes": 120})
	rules := save(map[string]any{"minutes": 30, "app": "steam:42"})
	if len(rules) != 2 {
		t.Fatalf("kurallar %v", rules)
	}
	if rules[0].(map[string]any)["app"] != nil {
		t.Errorf("bilgisayar sınırında uygulama var: %v", rules[0])
	}
	r := rules[1].(map[string]any)
	if app := r["app"].(map[string]any); app["id"] != "steam:42" || app["name"] != "Listedeki steam:42" || r["minutes"] != 30.0 {
		t.Fatalf("uygulama kuralı %v", r)
	}
	if rules = save(map[string]any{"minutes": 45, "app": "steam:42"}); len(rules) != 2 {
		t.Fatalf("aynı uygulamaya ikinci kural: %v", rules)
	}
	resultOf(t, c.call("balance.remove", map[string]any{"sid": kidSID, "id": r["id"]}))
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{`TEST\cocuk, Listedeki steam:42: 45 dk, kilitle`, `balance.remove`} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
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

// Ek süre: istek bilgisayardan gelir, telefon yanıtlar, ikinci yanıt eklemez.
func TestBalanceExtraTime(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	c, other := e.pairedClient("telefon"), e.pairedClient("ikinci")
	c.elevate()
	_, rule := ruleOf(t, resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 60, "action": "dim"})))
	resultOf(t, other.call("elevation.begin", map[string]any{"account": "yonetici", "password": authz.FakePassword}))
	id := int64(rule["id"].(float64))
	raw, _ := json.Marshal(map[string]any{"id": id})
	ask := protocol.Message{Method: "balance.ask", Params: raw}
	if localPolicy["balance.ask"] != authz.Paired || localPolicy["balance.answer"] != authz.Admin {
		t.Fatal("yerel kanalın yetkileri")
	}
	if got := errorOf(t, c.call("balance.ask", map[string]any{"id": id})).Code; got != protocol.CodeUnknownMethod {
		t.Errorf("telefon kendisi istedi: %s", got)
	}
	var res any
	for end := time.Now().Add(5 * time.Second); ; time.Sleep(10 * time.Millisecond) {
		var err *rpcError
		if res, err = e.control.balance(authz.Subject{ID: "yerel", Local: true}, ask); err == nil {
			break
		}
		if time.Now().After(end) {
			t.Fatal(err)
		}
	}
	b2, _ := json.Marshal(res)
	if !strings.Contains(string(b2), `"state":"pending"`) {
		t.Fatalf("istek görünmüyor: %s", b2)
	}
	_, rule = ruleOf(t, resultOf(t, c.call("balance.get", map[string]any{})))
	req := rule["request"].(map[string]any)["id"]
	waitFor(t, func() bool { return len(al.list()) > 0 })
	if got := al.list(); len(got) != 1 || got[0] != fmt.Sprintf("%v:cocuk:", req) {
		t.Fatalf("telefon bildirimi %v", al.list())
	}
	answer := map[string]any{"sid": kidSID, "id": id, "request": req, "minutes": 1441}
	if got := errorOf(t, c.call("balance.answer", answer)).Code; got != protocol.CodeInvalidParams {
		t.Errorf("bir günden uzun: %s", got)
	}
	answer["minutes"] = 30
	_, rule = ruleOf(t, resultOf(t, c.call("balance.answer", answer)))
	if rule["extraSeconds"] != 1800.0 || rule["remainingSeconds"].(float64) <= 3600 {
		t.Fatalf("ek süre %v", rule)
	}
	if got := reasonOf(t, other.call("balance.answer", answer)); got != "answered" {
		t.Errorf("ikinci yanıt %q", got)
	}
	if _, err := e.control.balance(authz.Subject{ID: "yerel", Local: true}, ask); err == nil || err.code != protocol.CodeConflict {
		t.Errorf("hemen yeni istek: %v", err)
	}
	waitFor(t, func() bool { return len(al.list()) > 1 })
	if got := al.list(); len(got) != 2 || got[1] != fmt.Sprintf("-%v", req) {
		t.Errorf("bildirim kalkmadı: %v", al.list())
	}
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"balance.ask", `TEST\cocuk: 30 dk ek süre`} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
}

// Ortak hesap ve ebeveyn parolası (ADR-0070).
func TestBalanceShared(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	c := e.pairedClient("telefon")
	share := map[string]any{"sid": parentSID, "shared": true, "account": "yonetici", "password": authz.FakePassword}
	save := map[string]any{"sid": parentSID, "minutes": 60, "action": "dim"}
	if got := reasonOf(t, c.call("balance.share", share)); got != "admin_required" {
		t.Fatalf("Yönetici Modu istenmedi: %q", got)
	}
	c.elevate()
	if got := reasonOf(t, c.call("balance.save", save)); got != "no_other_admin" {
		t.Fatalf("tek yöneticiye sınır: %q", got)
	}
	if got := reasonOf(t, c.call("balance.share", map[string]any{"sid": parentSID, "shared": true, "account": "yonetici", "password": "yanlis"})); got != "bad_password" {
		t.Fatalf("yanlış parola: %q", got)
	}
	r := resultOf(t, c.call("balance.share", share))
	if p := r["parent"].(map[string]any); p["set"] != false || p["account"] != `TEST\yonetici` {
		t.Fatalf("ekranı açan hesap %v", p)
	}
	if a := r["accounts"].([]any)[1].(map[string]any); a["shared"] != true {
		t.Fatalf("ortak değil %v", a)
	}
	resultOf(t, c.call("balance.save", save))
	save["action"] = "lock"
	if got := reasonOf(t, c.call("balance.save", save)); got != "shared_action" {
		t.Errorf("ortak hesapta kilit: %q", got)
	}

	// Ebeveyn parolası: ilk kez Windows yöneticisiyle, sonra kendisiyle değişir.
	if got := reasonOf(t, c.call("balance.password", map[string]any{"password": "anne-1", "current": "x", "account": "cocuk", "windowsPassword": authz.FakePassword})); got != "not_admin" {
		t.Errorf("standart hesapla parola: %q", got)
	}
	c.call("elevation.end", map[string]any{})
	r = resultOf(t, c.call("balance.password", map[string]any{"password": "anne-1", "account": "yonetici", "windowsPassword": authz.FakePassword}))
	if r["parent"].(map[string]any)["set"] != true || len(al.list()) != 0 {
		t.Fatalf("parola konmadı %v %v", r["parent"], al.list())
	}
	if got := reasonOf(t, c.call("balance.password", map[string]any{"password": "anne-2", "current": "yanlis"})); got != "bad_password" {
		t.Errorf("yanlış ebeveyn parolası: %q", got)
	}
	resultOf(t, c.call("balance.password", map[string]any{"password": "anne-2", "current": "anne-1", "resetRemote": true}))
	st := resultOf(t, c.call("elevation.status", map[string]any{}))
	if st["parentPassword"] != true {
		t.Errorf("durum %v", st)
	}
	resultOf(t, c.call("elevation.begin", map[string]any{"password": "anne-2"}))
	// Unutuldu: Windows yöneticisiyle sıfırlanır ve telefona bildirilir.
	resultOf(t, c.call("balance.password", map[string]any{"password": "anne-3", "account": "yonetici", "windowsPassword": authz.FakePassword}))
	if len(al.list()) != 1 || al.list()[0] != "reset:" {
		t.Errorf("sıfırlama bildirilmedi %v", al.list())
	}
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"ebeveyn parolası kondu", "ebeveyn parolası değişti, sıfırlama yalnız telefondan", "ebeveyn parolası sıfırlandı", `TEST\yonetici: ortak hesap`} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok", want)
		}
	}
	for _, secret := range []string{"anne-", "yanlis", authz.FakePassword} {
		if strings.Contains(log, secret) {
			t.Errorf("parola günlükte: %q", secret)
		}
	}
}

// Kapatma şifresi (ADR-0117).
func TestBalanceShutdownLock(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	lock := func(on bool, account, password string) map[string]any {
		return map[string]any{"on": on, "account": account, "password": password}
	}
	r := resultOf(t, c.call("balance.get", map[string]any{}))
	if on, ok := r["shutdownLock"].(bool); !ok {
		t.Skip("motor 1.9 öncesi")
	} else if on {
		t.Fatal("varsayılan kapalı olmalı")
	}
	if r := c.call("balance.shutdownLock", map[string]any{"password": authz.FakePassword}); r.Error == nil {
		t.Error("on olmadan kabul edildi")
	}
	if got := reasonOf(t, c.call("balance.shutdownLock", lock(true, "yonetici", "yanlis"))); got != "bad_password" {
		t.Errorf("yanlış parola: %q", got)
	}
	// Yönetici Modu gerekmez; parola kanıttır.
	r = resultOf(t, c.call("balance.shutdownLock", lock(true, "yonetici", authz.FakePassword)))
	if r["shutdownLock"] != true || r["parent"].(map[string]any)["account"] != `TEST\yonetici` {
		t.Fatalf("%v %v", r["shutdownLock"], r["parent"])
	}
	resultOf(t, c.call("balance.password", map[string]any{"password": "anne-1", "account": "yonetici", "windowsPassword": authz.FakePassword}))
	if got := reasonOf(t, c.call("balance.shutdownLock", lock(false, "yonetici", authz.FakePassword))); got != "bad_password" {
		t.Errorf("ebeveyn parolası varken Windows parolası: %q", got)
	}
	if r = resultOf(t, c.call("balance.shutdownLock", lock(false, "", "anne-1"))); r["shutdownLock"] != false {
		t.Errorf("kapanmadı %v", r["shutdownLock"])
	}
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventPower, Account: `TEST\cocuk`, Action: "shutdown"})
	c.elevate()
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"kapatma şifresi açıldı", "kapatma şifresi kapatıldı", `TEST\cocuk, parolayla kapatıldı`} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
	for _, secret := range []string{"anne-", "yanlis", authz.FakePassword} {
		if strings.Contains(log, secret) {
			t.Errorf("parola günlükte: %q", secret)
		}
	}
}

// "Şimdi çocuk kullanıyor": açmak yetki istemez, kapatmak ister (ADR-0071).
func TestBalanceChildMode(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	sid := map[string]any{"sid": parentSID}
	child := func(r map[string]any) any { return r["accounts"].([]any)[1].(map[string]any)["child"] }
	if got := reasonOf(t, c.call("balance.childOn", map[string]any{})); got != "no_child_mode" {
		t.Errorf("özellik kapalıyken: %q", got)
	}
	c.elevate()
	r := resultOf(t, c.call("balance.share", map[string]any{"sid": parentSID, "shared": true, "account": "yonetici", "password": authz.FakePassword}))
	if child(r) != "always" {
		t.Errorf("başlangıç %v", child(r))
	}
	if got := errorOf(t, c.call("balance.childOnly", sid)).Code; got != protocol.CodeInvalidParams {
		t.Errorf("on yok: %s", got)
	}
	if r = resultOf(t, c.call("balance.childOnly", map[string]any{"sid": parentSID, "on": true})); child(r) != "off" {
		t.Errorf("açılınca ebeveyn kullanıyor sayılmalı: %v", child(r))
	}
	c.call("elevation.end", map[string]any{})
	if r = resultOf(t, c.call("balance.childOn", sid)); child(r) != "on" {
		t.Errorf("açılmadı %v", child(r))
	}
	if got := reasonOf(t, c.call("balance.childOff", sid)); got != "admin_required" {
		t.Errorf("yetkisiz kapatma: %q", got)
	}
	if localPolicy["balance.childOn"] != authz.Paired || localPolicy["balance.childOff"] != authz.Admin || localPolicy["balance.childOnly"] != authz.Admin {
		t.Error("yerel yetkiler")
	}
	resultOf(t, c.call("elevation.begin", map[string]any{"password": authz.FakePassword}))
	if r = resultOf(t, c.call("balance.childOff", sid)); child(r) != "off" {
		t.Errorf("kapanmadı %v", child(r))
	}
	// Kimin kullandığı seçilir; çocuk kullanırken kardeşinin süresine geçmek Yönetici Modu ister.
	pick := func(name string) map[string]any {
		for _, a := range resultOf(t, c.call("balance.kidSave", map[string]any{"name": name}))["accounts"].([]any) {
			if a := a.(map[string]any); a["name"] == name {
				return map[string]any{"sid": parentSID, "profile": a["sid"]}
			}
		}
		t.Fatalf("%s eklenmedi", name)
		return nil
	}
	ayse, ali := pick("Ayşe"), pick("Ali")
	c.call("elevation.end", map[string]any{})
	resultOf(t, c.call("balance.childOn", ayse))
	if got := reasonOf(t, c.call("balance.childOn", ali)); got != "admin_required" {
		t.Errorf("kardeşine geçiş: %q", got)
	}
	resultOf(t, c.call("elevation.begin", map[string]any{"password": authz.FakePassword}))
	resultOf(t, c.call("balance.childOn", ali))
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{`TEST\yonetici: Ali kullanıyor`, `TEST\yonetici: çocuk kullanıyor`, `TEST\yonetici: ebeveyn kullanıyor`, "süre yalnız çocuk kullanırken sayılır"} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
}

func TestBalanceDaysAndHolidays(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	first := time.Now().UTC().Format("2006-01-02")
	holidays := map[string]any{"holidays": []any{map[string]any{"first": first, "last": first}}}
	if got := reasonOf(t, c.call("balance.holidays", holidays)); got != "admin_required" {
		t.Errorf("yetkisiz tatil: %q", got)
	}
	c.elevate()
	save := map[string]any{"sid": kidSID, "minutes": 60, "action": "lock", "dayMinutes": []int{70, 70, 70, 70, 70, 120, 120}}
	acc, rule := ruleOf(t, resultOf(t, c.call("balance.save", save)))
	if fmt.Sprint(rule["dayMinutes"]) != "[70 70 70 70 70 120 120]" || rule["minutes"] != 60.0 || rule["todayMinutes"] == 60.0 {
		t.Fatalf("günler %v %v", rule, acc["day"])
	}
	save["dayMinutes"] = []int{1, 2}
	if got := errorOf(t, c.call("balance.save", save)).Code; got != protocol.CodeInvalidParams {
		t.Errorf("eksik gün: %s", got)
	}
	r := resultOf(t, c.call("balance.holidays", holidays))
	if fmt.Sprint(r["holidays"]) != fmt.Sprintf("[map[first:%s last:%s]]", first, first) {
		t.Fatalf("tatil %v", r["holidays"])
	}
	if _, rule = ruleOf(t, r); rule["todayMinutes"] != 120.0 {
		t.Errorf("tatilde bugünün sınırı %v", rule["todayMinutes"])
	}
	holidays["holidays"] = []any{map[string]any{"first": "x", "last": first}}
	if got := errorOf(t, c.call("balance.holidays", holidays)).Code; got != protocol.CodeInvalidParams {
		t.Errorf("bozuk tarih: %s", got)
	}
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"günlere göre 70-70-70-70-70-120-120", first + " – " + first} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok", want)
		}
	}
}

func TestBalanceLocalPrivacy(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 60, "action": "dim"}))
	by := authz.Subject{ID: "yerel", Local: true}
	get := func(method string, params any) []map[string]any {
		raw, _ := json.Marshal(params)
		out, rerr := e.control.balance(by, protocol.Message{Method: method, Params: raw})
		if rerr != nil {
			t.Fatal(rerr)
		}
		raw, _ = json.Marshal(out)
		var r struct {
			Accounts []map[string]any `json:"accounts"`
		}
		if err := json.Unmarshal(raw, &r); err != nil {
			t.Fatal(err)
		}
		return r.Accounts
	}
	var l []map[string]any
	for range 100 {
		if l = get("balance.get", nil); l[0]["private"] == nil {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}
	if l[0]["sid"] != kidSID || l[0]["usedSeconds"] == nil || len(l[0]["rules"].([]any)) != 1 {
		t.Fatalf("kendi kullanımı görünmeli %v", l[0])
	}
	week := func(sid string) *rpcError {
		_, rerr := e.control.balance(by, protocol.Message{Method: "balance.week", Params: json.RawMessage(`{"sid":"` + sid + `"}`)})
		return rerr
	}
	if rerr := week(kidSID); rerr != nil {
		t.Errorf("kendi özeti: %v", rerr)
	}
	if rerr := week(parentSID); rerr == nil || rerr.code != protocol.CodePermissionDenied {
		t.Errorf("başkasının özeti: %v", rerr)
	}
	out, _ := e.control.balance(by, protocol.Message{Method: "balance.get", Params: json.RawMessage("{}")})
	if _, ok := out.(map[string]any)["doors"]; ok {
		t.Error("açık kapılar çocuğa göründü")
	}
	if x := l[1]; x["private"] != true || x["usedSeconds"] != nil || x["rules"] != nil || x["apps"] != nil || x["limited"] != false || x["admin"] != true {
		t.Fatalf("başkasının kullanımı göründü %v", x)
	}
	// Telefon hepsini görür.
	for _, a := range resultOf(t, c.call("balance.get", map[string]any{}))["accounts"].([]any) {
		if a.(map[string]any)["private"] != nil {
			t.Errorf("telefonda gizlendi %v", a)
		}
	}
}

func TestBalanceGuard(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	c := e.pairedClient("telefon")
	c.elevate()
	r := resultOf(t, c.call("balance.get", map[string]any{}))
	if fmt.Sprint(r["doors"]) != "[]" {
		t.Errorf("sınır yokken kapılar %v", r["doors"])
	}
	c.elevate()
	resultOf(t, c.call("balance.share", map[string]any{"sid": parentSID, "shared": true, "account": "yonetici", "password": authz.FakePassword}))
	r = resultOf(t, c.call("balance.save", map[string]any{"sid": parentSID, "minutes": 60, "action": "dim"}))
	if got := fmt.Sprint(r["doors"]); got != "[map[account:cocuk kind:unlimited]]" {
		t.Errorf("kapılar %v", got)
	}
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventOff, OffMs: 12 * 60_000})
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventNewAccount, Account: `TEST\yeni`})
	if got := strings.Join(al.list(), " "); !strings.HasSuffix(got, "off:12 account:yeni") {
		t.Errorf("uyarılar %q", got)
	}
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	if !strings.Contains(log, "balance.off") || !strings.Contains(log, "12 dk") || !strings.Contains(log, "balance.newAccount") {
		t.Errorf("günlük %s", log)
	}
}

func TestBalanceKids(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	add := map[string]any{"name": "Ayşe", "age": "5-7"}
	if got := reasonOf(t, c.call("balance.kidSave", add)); got != "admin_required" {
		t.Fatalf("yetkisiz: %q", got)
	}
	c.elevate()
	find := func(r map[string]any, sid string) map[string]any {
		for _, a := range r["accounts"].([]any) {
			if a := a.(map[string]any); a["sid"] == sid || sid == "" && a["kid"] == true {
				return a
			}
		}
		t.Fatalf("%q yok: %v", sid, r)
		return nil
	}
	r := resultOf(t, c.call("balance.kidSave", add))
	kid := find(r, "")
	if kid["name"] != "Ayşe" || kid["age"] != "5-7" || find(r, kidSID)["profile"] != "" {
		t.Fatalf("profil %v", kid)
	}
	if got := reasonOf(t, c.call("balance.kidSave", add)); got != "name_taken" {
		t.Errorf("aynı ad: %q", got)
	}
	if got := errorOf(t, c.call("balance.kidSave", map[string]any{"name": "Can", "age": "3"})).Code; got != protocol.CodeInvalidParams {
		t.Errorf("yaş: %s", got)
	}
	r = resultOf(t, c.call("balance.profile", map[string]any{"sid": kidSID, "profile": kid["sid"]}))
	if find(r, kidSID)["profile"] != kid["sid"] {
		t.Errorf("bağlanmadı %v", r)
	}
	r = resultOf(t, c.call("balance.kidRemove", map[string]any{"sid": kid["sid"]}))
	if find(r, kidSID)["profile"] != "" || len(r["accounts"].([]any)) != 2 {
		t.Errorf("silinmedi %v", r)
	}
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"Ayşe, yaş 5-7", "cocuk: Ayşe profili", "Ayşe: profil silindi"} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
}

func TestBalanceEvents(t *testing.T) {
	e, _, _, al := balanceEnv(t)
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventClock, JumpMs: 26 * 3600_000})
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventClock, JumpMs: -3600_000})
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventReached, Account: `TEST\cocuk`, Action: "lock"})
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventShadeClosed, Account: `TEST\cocuk`})
	e.control.BalanceEvent(digitalbalance.Event{Kind: digitalbalance.EventUnlock, Account: `TEST\cocuk`, Action: "parent"})
	if len(al.list()) != 1 || al.list()[0] != "closed:cocuk" {
		t.Fatalf("kapatılan ekran %v", al.list())
	}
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
	for _, want := range []string{"balance.clock 1560 dk ileri", "balance.clock 60 dk geri", `balance.reached TEST\cocuk, kilitle`, `balance.shadeClosed TEST\cocuk`, `balance.unlock TEST\cocuk, ebeveyn kullanıyor`} {
		if !got[want] {
			t.Errorf("%q yok: %v", want, got)
		}
	}
}

func TestBalanceHoursAndExceptions(t *testing.T) {
	e, _, _, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	hours := map[string]any{"sid": kidSID, "action": "lock", "windows": []any{
		map[string]any{"days": []int{1, 2, 3, 4, 5, 6, 7}, "from": "09:00", "to": "21:00"},
		map[string]any{"days": []int{5}, "from": "21:00", "to": "00:30"},
	}}
	exempt := map[string]any{"sid": kidSID, "app": "start:ders", "exempt": true}
	for m, p := range map[string]any{"balance.hours": hours, "balance.exempt": exempt} {
		if got := reasonOf(t, c.call(m, p)); got != "admin_required" {
			t.Errorf("%s yetkisiz: %s", m, got)
		}
		if localPolicy[m] != authz.Admin {
			t.Errorf("%s yerel yetkisi", m)
		}
	}
	c.elevate()
	acc, _ := ruleOf(t, resultOf(t, c.call("balance.hours", hours)))
	h := acc["hours"].(map[string]any)
	if len(acc["rules"].([]any)) != 0 {
		t.Fatal("kullanım saati günlük sınırlar arasında: eski uygulama yanlış gösterir")
	}
	if w := h["windows"].([]any); len(w) != 2 || fmt.Sprint(w[1]) != "map[days:[5] from:21:00 to:00:30]" || h["until"] == nil {
		t.Fatalf("saatler %v", h)
	}
	for _, bad := range []any{
		[]any{},
		[]any{map[string]any{"days": []int{8}, "from": "09:00", "to": "21:00"}},
		[]any{map[string]any{"days": []int{1}, "from": "9", "to": "21:00"}},
		[]any{map[string]any{"days": []int{1}, "from": "09:00", "to": "24:00"}},
		[]any{map[string]any{"days": []int{1}, "from": "09:00", "to": "09:00"}},
	} {
		if got := errorOf(t, c.call("balance.hours", map[string]any{"sid": kidSID, "action": "lock", "windows": bad})).Code; got != protocol.CodeInvalidParams {
			t.Errorf("%v: %s", bad, got)
		}
	}
	acc, rule := ruleOf(t, resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 60, "action": "lock", "offDays": []int{1, 2, 3, 4, 5, 6, 7}})))
	if rule["off"] != true || len(rule["offDays"].([]any)) != 7 {
		t.Fatalf("uygulanmayan günler %v", rule)
	}
	if got := acc["now"].(map[string]any)["reason"]; got != "hours" {
		t.Errorf("geçerli kural %v", acc["now"])
	}
	// Günleri bilmeyen eski uygulama onları silmez.
	if _, rule = ruleOf(t, resultOf(t, c.call("balance.save", map[string]any{"sid": kidSID, "minutes": 90, "action": "lock"}))); rule["off"] != true {
		t.Error("günler silindi")
	}
	acc, _ = ruleOf(t, resultOf(t, c.call("balance.exempt", exempt)))
	if x := acc["exempt"].([]any); len(x) != 1 || x[0].(map[string]any)["id"] != "start:ders" {
		t.Fatalf("istisnalar %v", x)
	}
	exempt["app"] = "exe:oyun.exe"
	if got := reasonOf(t, c.call("balance.exempt", exempt)); got != "weak_app" {
		t.Errorf("dosya adıyla tanınan uygulama %q", got)
	}
	acc, _ = ruleOf(t, resultOf(t, c.call("balance.exempt", map[string]any{"sid": kidSID, "app": "start:ders", "exempt": false})))
	if len(acc["exempt"].([]any)) != 0 {
		t.Error("istisna kalkmadı")
	}
	resultOf(t, c.call("balance.remove", map[string]any{"sid": kidSID, "id": h["id"]}))
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	for _, want := range []string{"kullanım saati 1-2-3-4-5-6-7 09:00-21:00, 5 21:00-00:30, kilitle", "start:ders: sınıra sayılmaz", "yeniden sayılır", `TEST\cocuk, kullanım saati`, "uygulanmayan gün 1-2"} {
		if !strings.Contains(log, want) {
			t.Errorf("günlükte %q yok: %s", want, log)
		}
	}
}

// Eklenti kurulu değilken: bölüm yine görünür ve kurulu olmadığını söyler, ebeveyn parolası konur ve sorulur.
func TestBalanceWithoutEngine(t *testing.T) {
	e, _, b, _ := balanceEnvAt(t, "")
	c := e.pairedClient("telefon")
	if got := b.Info().State; got != digitalbalance.StateAbsent {
		t.Fatalf("durum %s", got)
	}
	caps := resultOf(t, c.call("device.capabilities", map[string]any{}))["capabilities"].(map[string]any)
	if caps["balance.limit"] != "available" || caps["balance.app"] != "unsupported" || caps["balance.extra"] != "unsupported" {
		t.Errorf("yetenekler %v %v %v", caps["balance.limit"], caps["balance.app"], caps["balance.extra"])
	}
	got := resultOf(t, c.call("balance.get", map[string]any{}))
	if eng, _ := got["engine"].(map[string]any); eng["state"] != "absent" || len(got["accounts"].([]any)) != 0 {
		t.Errorf("uzaktan %v", got)
	}
	if got := reasonOf(t, c.call("balance.week", map[string]any{"sid": kidSID})); got != "balance_stopped" {
		t.Errorf("week %q", got)
	}
	c.elevate()
	share := map[string]any{"sid": kidSID, "shared": true, "account": "yonetici", "password": authz.FakePassword}
	if got := reasonOf(t, c.call("balance.share", share)); got != "balance_stopped" {
		t.Errorf("share %q", got)
	}
	r := resultOf(t, c.call("balance.password", map[string]any{"password": "anne-1", "account": "yonetici", "windowsPassword": authz.FakePassword}))
	if r["parent"].(map[string]any)["set"] != true || len(r["accounts"].([]any)) != 0 {
		t.Errorf("parola %v", r)
	}
	if got := reasonOf(t, c.call("balance.password", map[string]any{"password": "anne-2", "current": "yanlis"})); got != "bad_password" {
		t.Errorf("yanlış parola %q", got)
	}
	// Bilgisayarın kendi sayfası açılır: kurma kartı ve ebeveyn parolası görünür.
	v, rerr := e.control.balance(authz.Subject{ID: "yerel", Local: true}, protocol.Message{Method: "balance.get"})
	if rerr != nil {
		t.Fatal(rerr.code)
	}
	r = map[string]any{}
	raw, _ := json.Marshal(v)
	if err := json.Unmarshal(raw, &r); err != nil {
		t.Fatal(err)
	}
	engine, _ := r["engine"].(map[string]any)
	if len(r["accounts"].([]any)) != 0 || engine["state"] != "absent" || engine["limits"] != false || r["parent"].(map[string]any)["set"] != true {
		t.Errorf("yerel %v", r)
	}
}
