package devicelock

import (
	"errors"
	"path/filepath"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/parent"
)

const kid, other, adult = "S-kid", "S-other", "S-adult"

type rig struct {
	*Service
	db      *db.DB
	console string
	err     error
	changes chan struct{}
}

func newRig(t *testing.T, ttl time.Duration) *rig {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	r := &rig{db: d, console: kid, changes: make(chan struct{}, 50)}
	r.open(t, ttl)
	return r
}

func (r *rig) open(t *testing.T, ttl time.Duration) {
	t.Helper()
	var err error
	r.Service, err = Open(Options{DB: r.db, TTL: ttl, Changed: func() { r.changes <- struct{}{} },
		Console: func() (string, error) { return r.console, r.err },
		Accounts: func() ([]parent.Account, error) {
			return []parent.Account{{SID: kid, Name: `PC\cocuk`}, {SID: other, Name: `PC\misafir`}, {SID: adult, Name: `PC\anne`, Admin: true}}, nil
		}})
	if err != nil {
		t.Fatal(err)
	}
}

func TestLock(t *testing.T) {
	r := newRig(t, 0)
	for _, bad := range [][]string{nil, {adult}, {"yok"}, {kid, adult}} {
		if _, err := r.Ask(Lock{Manager: "a", Accounts: bad}); !errors.Is(err, ErrAccounts) {
			t.Errorf("%v: %v", bad, err)
		}
	}
	if asked, err := r.Ask(Lock{Manager: "a", Name: "Telefon", Accounts: []string{kid}}); !asked || err != nil {
		t.Fatal(asked, err)
	}
	if _, err := r.Ask(Lock{Manager: "b", Accounts: []string{kid}}); !errors.Is(err, ErrOther) {
		t.Fatal(err)
	}
	if _, locked := r.LockedBy(""); locked {
		t.Fatal("onaysız kilitlendi")
	}
	if err := r.Approve("b"); !errors.Is(err, ErrNone) { // onaylayan başka bir istek görmüştü
		t.Fatal(err)
	}
	if err := r.Approve("a"); err != nil {
		t.Fatal(err)
	}
	r.open(t, 0) // hizmet yeniden başladı
	if by, locked := r.LockedBy(""); !locked || by != "Telefon" {
		t.Fatal(by, locked)
	}
	if _, locked := r.LockedBy("b"); !locked {
		t.Fatal("öteki kumandaya kilitli değil")
	}
	if _, locked := r.LockedBy("a"); locked {
		t.Fatal("yöneticiye kilitli")
	}
	r.console = adult
	if _, locked := r.LockedBy(""); locked {
		t.Fatal("kilitli olmayan hesapta")
	}
	r.err = errors.New("oturum yok")
	if _, locked := r.LockedBy(""); !locked {
		t.Fatal("hesap bilinmezken açık")
	}
	r.err, r.console = nil, other

	// Yöneticinin değişikliği yeniden onay istemez.
	if asked, err := r.Ask(Lock{Manager: "a", Name: "Telefon", Accounts: []string{kid, other}}); asked || err != nil {
		t.Fatal(asked, err)
	}
	if _, locked := r.LockedBy(""); !locked {
		t.Fatal("eklenen hesap kilitli değil")
	}
	if _, err := r.Ask(Lock{Manager: "b", Accounts: []string{kid}}); !errors.Is(err, ErrOther) {
		t.Fatal(err)
	}

	// Yöneticinin eşleşmesi kalkarsa kilit sürer; aynı kimlikle dönen de yönetici olamaz.
	if err := r.Forget("a"); err != nil {
		t.Fatal(err)
	}
	if by, locked := r.LockedBy("a"); !locked || by != "Telefon" {
		t.Fatal(by, locked)
	}
	if asked, err := r.Ask(Lock{Manager: "b", Name: "Tablet", Accounts: []string{kid}}); !asked || err != nil {
		t.Fatal(asked, err)
	}
	if !r.Deny() || r.Lock() == nil {
		t.Fatal("ret kilidi bozdu")
	}
	if err := r.Remove(); err != nil || r.Lock() != nil {
		t.Fatal(err)
	}
	if err := r.Remove(); !errors.Is(err, ErrNone) {
		t.Fatal(err)
	}
}

func TestRequestExpires(t *testing.T) {
	r := newRig(t, 30*time.Millisecond)
	if _, err := r.Ask(Lock{Manager: "a", Accounts: []string{kid}}); err != nil {
		t.Fatal(err)
	}
	<-r.changes
	select {
	case <-r.changes:
	case <-time.After(5 * time.Second):
		t.Fatal("süre dolmadı")
	}
	if req, _ := r.Request(); req != nil {
		t.Fatal(req)
	}
	if err := r.Approve("a"); !errors.Is(err, ErrNone) {
		t.Fatal(err)
	}
}

// Verilen hesap yalnız başkasındayken kilitlidir; yönetici hesabı da böyle seçilebilir (ADR-0106).
func TestOwnAccount(t *testing.T) {
	r := newRig(t, 0)
	own, given := true, false
	handed := func(sid string) (bool, bool) { return own && sid == adult, given && sid == adult }
	r.o.Handed = handed
	if list, err := r.Lockable(); err != nil || len(list) != 3 {
		t.Fatal(list, err)
	}
	if _, err := r.Ask(Lock{Manager: "a", Accounts: []string{adult, kid}}); err != nil {
		t.Fatal(err)
	}
	if err := r.Approve("a"); err != nil {
		t.Fatal(err)
	}
	r.open(t, 0) // hizmet yeniden başladı
	r.o.Handed = handed
	r.console = adult
	check := func(want bool) {
		t.Helper()
		if _, locked := r.LockedBy(""); locked != want {
			t.Fatalf("kilitli = %v", locked)
		}
	}
	r.Refresh()
	for len(r.changes) > 0 {
		<-r.changes
	}
	check(false)
	given = true
	r.Refresh()
	r.Refresh()
	check(true)
	if len(r.changes) != 1 {
		t.Fatalf("%d haber", len(r.changes))
	}
	r.console = kid
	check(true)
	r.console = adult
	given = false
	check(false)
	own = false // artık verilemiyor: kendi hesabı kilitli kalmasın
	check(false)
	if _, err := r.Ask(Lock{Manager: "a", Accounts: []string{adult}}); !errors.Is(err, ErrAccounts) {
		t.Fatal(err)
	}
}
