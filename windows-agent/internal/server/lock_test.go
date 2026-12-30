package server

import (
	"context"
	"errors"
	"fmt"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/devicelock"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/parent"
)

const parentPassword = "ebeveyn-1"

type lockRig struct {
	*adminEnv
	console atomic.Pointer[string]
	parent  *parent.Service
	set     *fakeSettings
	alerts  *fakeClockAlerts
}

func lockEnv(t *testing.T) *lockRig { t.Helper(); return lockEnvAt(t, "") }

// lockEnvAt: addr verilirse gerçek Dijital denge motoruyla.
func lockEnvAt(t *testing.T, addr string) *lockRig {
	t.Helper()
	r := &lockRig{alerts: &fakeClockAlerts{}}
	kid := kidSID
	r.console.Store(&kid)
	var az *authz.Manager
	var control atomic.Pointer[ControlServer]
	var b *digitalbalance.Bridge
	r.parent = testParent(t, func(key string, f func() error) error { return az.Try(key, f) }, &b)
	b = newTestBridge(t, addr, func() *parent.Service { return r.parent }, func(digitalbalance.Event) {}, func() {
		if c := control.Load(); c != nil {
			c.BalanceChanged()
		}
	})
	d, err := db.Open(filepath.Join(t.TempDir(), "lock.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	l, err := devicelock.Open(devicelock.Options{DB: d, Changed: func() { control.Load().LockChanged() }, Handed: b.Handed,
		Console: func() (string, error) {
			if s := *r.console.Load(); s != "" {
				return s, nil
			}
			return "", errors.New("oturum yok")
		},
		Accounts: func() ([]parent.Account, error) {
			return []parent.Account{{SID: kidSID, Name: `TEST\cocuk`}, {SID: parentSID, Name: `TEST\yonetici`, Admin: true}}, nil
		}})
	if err != nil {
		t.Fatal(err)
	}
	e, a, set := managedEnv(t, func(d *ControlDeps) {
		d.Balance, d.Parent, d.Lock, d.ClockAlerts = b, r.parent, l, r.alerts
		az = testAuthz(t, func(o *authz.Options) {
			o.Admins, o.Parent, o.ParentSet = authz.FakeVerifier{}, r.parent.Check, r.parent.Set
			o.LockedBy = func(s string) (string, bool) { return l.LockedBy(ClientOf(s)) }
			o.Permitted = func(s string) bool { return ClientOf(s) == "" && l.Permitted() > 0 }
		})
		d.Authz = az
	})
	control.Store(e.control)
	if addr != "" {
		ctx, cancel := context.WithCancel(context.Background())
		done := make(chan struct{})
		go func() { defer close(done); b.Run(ctx) }()
		t.Cleanup(func() { cancel(); <-done })
		waitFor(t, func() bool { return b.Info().State == digitalbalance.StateReady })
	}
	srv := httptest.NewServer(a.Handler())
	t.Cleanup(srv.Close)
	r.adminEnv = &adminEnv{env: e, admin: a, aurl: "ws" + strings.TrimPrefix(srv.URL, "http") + "/admin"}
	r.set = set
	return r
}

func (r *lockRig) onScreen(sid string) { r.console.Store(&sid); r.control.LockChanged() }

func TestLock(t *testing.T) {
	r := lockEnv(t)
	phone, other := r.pairedClient("telefon"), r.pairedClient("cocuk-telefonu")
	pc, err := r.dialAdmin(adminToken) // Windows parolasıyla açık yetki
	if err != nil {
		t.Fatal(err)
	}
	other.elevate()
	none := map[string]any{}
	want := map[string]any{"accounts": []string{kidSID}}
	set := map[string]any{"allowClipboard": false}
	v := resultOf(t, phone.call("lock.get", none))
	if v["state"] != "off" || v["parentPassword"] != false || len(v["accounts"].([]any)) != 1 {
		t.Fatalf("ilk durum %v", v)
	}
	if got := errorOf(t, phone.call("lock.set", map[string]any{"accounts": []string{parentSID}})).Code; got != "invalid_params" {
		t.Errorf("yönetici hesabı: %s", got)
	}
	if v = resultOf(t, phone.call("lock.set", want)); v["state"] != "pending" || v["mine"] != true || v["effective"] != false {
		t.Fatalf("istek %v", v)
	}
	pc.waitEvent("lock.changed")
	if got := reasonOf(t, other.call("lock.set", want)); got != "locked" {
		t.Errorf("ikinci istek %q", got)
	}
	other.call("lock.cancel", none) // başkasının isteğini geri alamaz
	if v = resultOf(t, pc.call("lock.get", none)); v["state"] != "pending" || v["manager"] != "telefon" {
		t.Fatalf("bilgisayarda %v", v)
	}

	// Onay ebeveyn parolası ister; yoksa önce konur.
	yes := map[string]any{"approve": true, "password": parentPassword}
	if got := reasonOf(t, pc.call("lock.answer", yes)); got != "parent_password" {
		t.Errorf("parolasız onay %q", got)
	}
	resultOf(t, pc.call("balance.password", map[string]any{"password": parentPassword, "account": "yonetici", "windowsPassword": authz.FakePassword}))
	if got := reasonOf(t, pc.call("lock.answer", map[string]any{"approve": true, "password": authz.FakePassword})); got != "bad_password" {
		t.Errorf("Windows parolasıyla onay %q", got)
	}
	resultOf(t, pc.call("admin.settings.set", set))
	if v = resultOf(t, pc.call("lock.answer", yes)); v["state"] != "on" || v["effective"] != true {
		t.Fatalf("onay %v", v)
	}
	if got := errorOf(t, pc.call("lock.answer", yes)).Code; got != "invalid_params" {
		t.Errorf("ikinci yanıt %s", got)
	}

	// Kilitten önce açılmış yetkiler biter, Windows parolası yeniden açamaz.
	for name, c := range map[string]*client{"bilgisayar": pc, "öteki kumanda": other} {
		waitFor(t, func() bool { return resultOf(t, c.call("elevation.status", none))["active"] == false })
		if st := resultOf(t, c.call("elevation.status", none)); st["lockedBy"] != "telefon" || st["parentPassword"] != true {
			t.Errorf("%s: %v", name, st)
		}
		if got := reasonOf(t, c.call("admin.settings.set", set)); got != "admin_required" {
			t.Errorf("%s ayar %q", name, got)
		}
		if got := reasonOf(t, c.call("elevation.begin", map[string]any{"password": authz.FakePassword})); got != "bad_password" {
			t.Errorf("%s Windows parolası %q", name, got)
		}
		if got := reasonOf(t, c.call("elevation.begin", map[string]any{"account": "yonetici", "password": authz.FakePassword})); got != "locked" {
			t.Errorf("%s yönetici hesabı %q", name, got)
		}
		if got := reasonOf(t, c.call("balance.password", map[string]any{"password": "yeni-1234", "account": "yonetici", "windowsPassword": authz.FakePassword})); got != "locked" {
			t.Errorf("%s parola sıfırlama %q", name, got)
		}
		if got := reasonOf(t, c.call("balance.password", map[string]any{"password": "", "current": parentPassword})); got != "locked" {
			t.Errorf("%s parola kaldırma %q", name, got)
		}
	}
	if got := reasonOf(t, pc.call("lock.remove", none)); got != "admin_required" {
		t.Errorf("parolasız kaldırma %q", got)
	}
	if got := reasonOf(t, other.call("lock.remove", none)); got != "locked" {
		t.Errorf("öteki kumanda kaldırdı %q", got)
	}

	// Yönetici etkilenmez.
	phone.elevate()
	resultOf(t, phone.call("admin.settings.set", set))
	if v = resultOf(t, phone.call("lock.set", want)); v["state"] != "on" {
		t.Errorf("yöneticinin değişikliği onay istedi: %v", v)
	}

	// Kilitli olmayan hesap ekrandayken bilgisayar serbesttir; hesap değişince yeniden kapanır.
	r.onScreen(parentSID)
	pc.elevate()
	resultOf(t, pc.call("admin.settings.set", set))
	r.onScreen(kidSID)
	waitFor(t, func() bool { return resultOf(t, pc.call("elevation.status", none))["active"] == false })
	r.onScreen("")
	if st := resultOf(t, pc.call("elevation.status", none)); st["lockedBy"] != "telefon" {
		t.Errorf("ekranda kimse yokken %v", st)
	}
	r.onScreen(kidSID)

	// Ebeveyn parolası kilitli hesapta da açar ve kilidi kaldırabilir.
	resultOf(t, pc.call("elevation.begin", map[string]any{"password": parentPassword}))
	resultOf(t, pc.call("admin.settings.set", set))
	if v = resultOf(t, pc.call("lock.remove", none)); v["state"] != "off" {
		t.Fatalf("kaldırma %v", v)
	}
	other.elevate()
}

// Yöneticinin eşleşmesi kaldırılınca kilit sürer.
func TestLockManagerRevoked(t *testing.T) {
	r := lockEnv(t)
	phone, tablet := r.pairedClient("telefon"), r.pairedClient("tablet")
	pc, err := r.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	resultOf(t, pc.call("balance.password", map[string]any{"password": parentPassword, "account": "yonetici", "windowsPassword": authz.FakePassword}))
	want := map[string]any{"accounts": []string{kidSID}}
	resultOf(t, phone.call("lock.set", want))
	resultOf(t, pc.call("lock.answer", map[string]any{"approve": true, "password": parentPassword}))
	resultOf(t, pc.call("elevation.begin", map[string]any{"password": parentPassword}))
	resultOf(t, pc.call("admin.devices.revoke", map[string]any{"clientId": "telefon"}))
	if v := resultOf(t, tablet.call("lock.get", map[string]any{})); v["state"] != "on" || v["managerGone"] != true || v["mine"] != false {
		t.Fatalf("%v", v)
	}
	if got := resultOf(t, r.pairedClient("telefon").call("lock.get", map[string]any{})); got["mine"] != false {
		t.Fatalf("aynı kimlikle eşleşen yönetici oldu: %v", got)
	}
	if v := resultOf(t, tablet.call("lock.set", want)); v["state"] != "pending" {
		t.Fatalf("%v", v)
	}
	if v := resultOf(t, pc.call("lock.answer", map[string]any{"approve": false})); v["state"] != "on" {
		t.Fatalf("ret %v", v)
	}
}

func TestLockUnsupported(t *testing.T) {
	c := newEnv(t, nil).pairedClient("telefon")
	if got := reasonOf(t, c.call("lock.get", map[string]any{})); got != "unsupported" {
		t.Errorf("%q", got)
	}
}

// Kendi hesabında kilit "Birine ver" ile başlar, geri alınca biter; hesap yönetici olsa da Windows
// parolası açmaz (ADR-0106).
func TestLockHandedAccount(t *testing.T) {
	r := lockEnvAt(t, balanceEngine(t))
	phone, other := r.pairedClient("telefon"), r.pairedClient("tablet")
	r.onScreen(parentSID)
	phone.elevate()
	none, sid := map[string]any{}, map[string]any{"sid": parentSID}
	resultOf(t, phone.call("balance.share", map[string]any{"sid": parentSID, "shared": true, "account": "yonetici", "password": authz.FakePassword}))
	account := func() map[string]any {
		for _, a := range resultOf(t, phone.call("lock.get", none))["accounts"].([]any) {
			if a := a.(map[string]any); a["name"] == "yonetici" {
				return a
			}
		}
		return nil
	}
	if a := account(); a != nil {
		t.Fatalf("verilemeyen yönetici hesabı seçilebiliyor: %v", a)
	}
	resultOf(t, phone.call("balance.childOnly", map[string]any{"sid": parentSID, "on": true}))
	waitFor(t, func() bool { return account() != nil })
	if a := account(); a["own"] != true || a["admin"] != true {
		t.Fatalf("hesap %v", a)
	}
	pw := parentPassword
	if _, err := r.parent.SetParent("t", parent.Change{New: &pw, Account: "yonetici", Password: authz.FakePassword}); err != nil {
		t.Fatal(err)
	}
	resultOf(t, phone.call("lock.set", map[string]any{"accounts": []string{parentSID}}))
	pc, err := r.dialAdmin(adminToken)
	if err != nil {
		t.Fatal(err)
	}
	resultOf(t, pc.call("lock.answer", map[string]any{"approve": true, "password": parentPassword}))
	effective := func() bool { return resultOf(t, other.call("lock.get", none))["effective"].(bool) }
	if effective() {
		t.Fatal("verilmeden kilitlendi")
	}
	resultOf(t, other.call("balance.childOn", sid))
	waitFor(t, effective)
	if got := reasonOf(t, other.call("elevation.begin", map[string]any{"account": "yonetici", "password": authz.FakePassword})); got != "locked" {
		t.Fatalf("Windows parolası: %q", got)
	}
	resultOf(t, other.call("elevation.begin", map[string]any{"password": parentPassword}))
	resultOf(t, other.call("balance.childOff", sid))
	waitFor(t, func() bool { return !effective() })
}

// lockNow parolayı koyup kilidi phone adına onaylatır; bilgisayarın yetkisiz bağlantısını döner.
func (r *lockRig) lockNow(phone *client) *client {
	r.t.Helper()
	pw := parentPassword
	if _, err := r.parent.SetParent("t", parent.Change{New: &pw, Account: "yonetici", Password: authz.FakePassword}); err != nil {
		r.t.Fatal(err)
	}
	resultOf(r.t, phone.call("lock.set", map[string]any{"accounts": []string{kidSID}}))
	pc, err := r.dialAdmin(adminToken)
	if err != nil {
		r.t.Fatal(err)
	}
	pc.call("elevation.end", map[string]any{})
	resultOf(r.t, pc.call("lock.answer", map[string]any{"approve": true, "password": parentPassword}))
	return pc
}

// İzin parolasız 10 dakikalık yetki verir ama kilidi kaldırmaya yetmez (ADR-0107).
func TestLockPermit(t *testing.T) {
	r := lockEnv(t)
	phone, other := r.pairedClient("telefon"), r.pairedClient("cocuk-telefonu")
	pc := r.lockNow(phone)
	none, set := map[string]any{}, map[string]any{"allowClipboard": false}
	errorOf(t, pc.call("elevation.begin", none)) // izin yokken parola gerekir
	if v := resultOf(t, pc.call("lock.ask", none)); v["asking"] != true {
		t.Fatalf("istek %v", v)
	}
	resultOf(t, pc.call("lock.ask", none)) // yinelenen istek yeni bildirim çıkarmaz
	if got := r.alerts.list(); len(got) != 1 || got[0] != "ask:cocuk:1" {
		t.Fatalf("bildirim %v", got)
	}
	if got := reasonOf(t, other.call("lock.permit", map[string]any{"allow": true})); got != "locked" {
		t.Fatalf("başka cihaz izin verdi: %q", got)
	}
	resultOf(t, phone.call("lock.permit", map[string]any{"allow": false}))
	if got := reasonOf(t, pc.call("lock.ask", none)); got != "too_soon" {
		t.Fatalf("reddin ardından: %q", got)
	}
	if v := resultOf(t, phone.call("lock.permit", map[string]any{"allow": true})); v["permitSeconds"].(float64) < 590 {
		t.Fatalf("izin %v", v)
	}
	if v := resultOf(t, pc.call("elevation.status", none)); v["permit"] != true {
		t.Fatalf("durum %v", v)
	}
	if v := resultOf(t, other.call("elevation.status", none)); v["permit"] != nil {
		t.Fatalf("izin başka kumandaya da geçti: %v", v)
	}
	resultOf(t, pc.call("elevation.begin", none))
	resultOf(t, pc.call("admin.settings.set", set))
	if got := reasonOf(t, pc.call("lock.remove", none)); got != "locked" {
		t.Fatalf("izinle kilit kalktı: %q", got)
	}
	id := "telefon"
	if got := reasonOf(t, pc.call("admin.devices.revoke", map[string]any{"clientId": id})); got != "locked" {
		t.Fatalf("izinle yönetici silindi: %q", got)
	}
	resultOf(t, phone.call("lock.permit", map[string]any{"allow": false}))
	if got := reasonOf(t, pc.call("admin.settings.set", set)); got != "admin_required" {
		t.Fatalf("izin bitince yetki kaldı: %q", got)
	}
	errorOf(t, pc.call("elevation.begin", none)) // izin yokken parola gerekir
}

func TestLockCodeAndBackup(t *testing.T) {
	r := lockEnv(t)
	phone, tablet, other := r.pairedClient("telefon"), r.pairedClient("tablet"), r.pairedClient("cocuk-telefonu")
	pc := r.lockNow(phone)
	none := map[string]any{}
	if got := errorOf(t, pc.call("lock.recover", map[string]any{"code": "1"})).Code; got != "invalid_params" {
		t.Fatalf("kod yokken: %s", got)
	}
	if got := reasonOf(t, other.call("lock.code", none)); got != "locked" {
		t.Fatalf("başka cihaz kod aldı: %q", got)
	}
	old := resultOf(t, phone.call("lock.code", none))["code"].(string)
	v := resultOf(t, phone.call("lock.code", none))
	code := v["code"].(string)
	if len(code) != 12 || code == old || v["recovery"] != true || len(v["devices"].([]any)) != 2 {
		t.Fatalf("kod %v", v)
	}
	if v := resultOf(t, other.call("lock.get", none)); v["managers"] != nil || v["devices"] != nil || v["code"] != nil {
		t.Fatalf("yönetmeyen görüyor: %v", v)
	}
	tid := "tablet"
	if got := reasonOf(t, other.call("lock.manager", map[string]any{"id": tid, "on": true})); got != "locked" {
		t.Fatalf("başka cihaz yönetici ekledi: %q", got)
	}
	resultOf(t, phone.call("lock.manager", map[string]any{"id": tid, "on": true}))
	// Yedek, kayıp cihazın yetkisini siler; tek kalınca kendini çıkaramaz.
	resultOf(t, tablet.call("lock.manager", map[string]any{"id": "telefon", "on": false}))
	if v := resultOf(t, phone.call("lock.get", none)); v["mine"] != false || v["manager"] != "tablet" {
		t.Fatalf("yetki silinmedi: %v", v)
	}
	if got := errorOf(t, tablet.call("lock.manager", map[string]any{"id": tid, "on": false})).Code; got != "invalid_params" {
		t.Fatalf("son yönetici: %s", got)
	}
	if got := reasonOf(t, pc.call("lock.recover", map[string]any{"code": old})); got != "bad_password" {
		t.Fatalf("eski kod: %q", got)
	}
	if v := resultOf(t, pc.call("lock.recover", map[string]any{"code": code[:4] + " " + code[4:8] + "-" + code[8:]})); v["state"] != "off" {
		t.Fatalf("kodla açılmadı: %v", v)
	}
	if got := r.alerts.list(); len(got) != 1 || got[0] != "open:cocuk:1" {
		t.Fatalf("bildirim %v", got)
	}
}

// Seçilen işlevler onayda kilide geçer, sonra onaysız değişir; izin sürerken açıktır (ADR-0109).
func TestLockFunctions(t *testing.T) {
	r := lockEnv(t)
	phone := r.pairedClient("telefon")
	pc := r.lockNow(phone)
	none := map[string]any{}
	want := func(v map[string]any, functions, closed string) {
		t.Helper()
		if got := fmt.Sprint(v["functions"], v["closed"]); got != functions+" "+closed {
			t.Fatalf("işlevler %s, beklenen %s %s", got, functions, closed)
		}
	}
	want(resultOf(t, pc.call("lock.get", none)), "[]", "[]")
	set := func(f ...string) map[string]any {
		return map[string]any{"accounts": []string{kidSID}, "functions": append([]string{}, f...)}
	}
	if got := errorOf(t, phone.call("lock.set", set("uçuş"))).Code; got != "invalid_params" {
		t.Fatalf("bilinmeyen işlev: %s", got)
	}
	want(resultOf(t, phone.call("lock.set", set("power", "files", "power"))), "[files power]", "[files power]")
	want(resultOf(t, phone.call("lock.set", map[string]any{"accounts": []string{kidSID}})), "[files power]", "[files power]") // 7.4.3 kumandası
	want(resultOf(t, phone.call("lock.permit", map[string]any{"allow": true})), "[files power]", "[]")
	want(resultOf(t, phone.call("lock.permit", map[string]any{"allow": false})), "[files power]", "[files power]")
	r.onScreen(parentSID)
	want(resultOf(t, pc.call("lock.get", none)), "[files power]", "[]")
	r.onScreen(kidSID)
	want(resultOf(t, phone.call("lock.set", set())), "[]", "[]")
	all := "[screen files messages camera audio power app]"
	if v := resultOf(t, phone.call("lock.set", set("app", "files"))); fmt.Sprint(v["known"]) != all { // uygulamanın tamamı (ADR-0110)
		t.Fatalf("bilinenler %v", v["known"])
	} else {
		want(v, "[app files]", all)
	}
	resultOf(t, phone.call("lock.remove", none))
	want(resultOf(t, phone.call("lock.set", set("screen"))), "[screen]", "[]")
	want(resultOf(t, pc.call("lock.answer", map[string]any{"approve": true, "password": parentPassword})), "[screen]", "[screen]")
}
