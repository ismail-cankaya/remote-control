package server

import (
	"errors"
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
}

func lockEnv(t *testing.T) *lockRig {
	t.Helper()
	r := &lockRig{}
	kid := kidSID
	r.console.Store(&kid)
	var az *authz.Manager
	var b *digitalbalance.Bridge
	r.parent = testParent(t, func(key string, f func() error) error { return az.Try(key, f) }, &b)
	b = newTestBridge(t, "", func() *parent.Service { return r.parent }, func(digitalbalance.Event) {}, func() {})
	d, err := db.Open(filepath.Join(t.TempDir(), "lock.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	var control atomic.Pointer[ControlServer]
	l, err := devicelock.Open(devicelock.Options{DB: d, Changed: func() { control.Load().LockChanged() },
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
		d.Balance, d.Parent, d.Lock = b, r.parent, l
		az = testAuthz(t, func(o *authz.Options) {
			o.Admins, o.Parent, o.ParentSet = authz.FakeVerifier{}, r.parent.Check, r.parent.Set
			o.LockedBy = func(s string) (string, bool) { return l.LockedBy(ClientOf(s)) }
		})
		d.Authz = az
	})
	control.Store(e.control)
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
