package parent

import (
	"errors"
	"path/filepath"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
)

const (
	kidSID      = "S-1-5-21-1-1001"
	adultSID    = "S-1-5-21-1-1002"
	winPassword = "windows-parolasi"
)

type rig struct {
	*Service
	t       *testing.T
	db      *db.DB
	limited map[string]bool
	shared  map[string]bool
	changes int
	blank   bool // Windows hesabının parolası yok
	paired  bool
}

func (r *rig) Limited(sid string) bool { return r.limited[sid] }
func (r *rig) Shared(sid string) bool  { return r.shared[sid] }
func (r *rig) NeedsOpener() bool       { return len(r.shared) > 0 }
func (r *rig) Name(string) string      { return "" }

func newRig(t *testing.T) *rig {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	r := &rig{t: t, db: d, limited: map[string]bool{}, shared: map[string]bool{}, paired: true}
	r.open()
	return r
}

func (r *rig) open() {
	r.t.Helper()
	m, err := authz.NewManager(authz.Options{DB: r.db})
	if err != nil {
		r.t.Fatal(err)
	}
	r.Service, err = Open(Options{DB: r.db, Try: m.Try, Limits: r, Changed: func() { r.changes++ }, Paired: func() bool { return r.paired },
		Accounts: func() ([]Account, error) {
			return []Account{{SID: kidSID, Name: `PC\cocuk`}, {SID: adultSID, Name: `PC\anne`, Admin: true}}, nil
		},
		Windows: func(account, password string) (string, error) {
			switch {
			case r.blank && password == "":
				return "", authz.ErrBlank
			case r.blank || password != winPassword:
				return "", errors.New("yanlış")
			case account == `PC\anne`:
				return adultSID, nil
			}
			return "", authz.ErrNotAdmin
		}})
	if err != nil {
		r.t.Fatal(err)
	}
	r.rounds = 2
}

func TestParentPassword(t *testing.T) {
	r := newRig(t)
	str := func(s string) *string { return &s }
	change := func(c Change, want error) bool {
		t.Helper()
		reset, err := r.SetParent("telefon", c)
		if want == nil && err != nil || want != nil && !errors.Is(err, want) {
			t.Fatalf("%+v: %v, beklenen %v", c, err, want)
		}
		return reset
	}
	anne := Change{Account: `PC\anne`, Password: winPassword}
	with := func(c Change, password string) Change { c.New = &password; return c }
	change(with(anne, "abc"), ErrInvalid)
	change(Change{New: str("ebeveyn")}, authz.ErrPasswordRequired)
	change(Change{New: str("")}, ErrInvalid)
	was := r.State().Revision
	if change(with(anne, "ebeveyn"), nil) {
		t.Fatal("ilk koyma sıfırlama sayıldı")
	}
	if r.State().Revision == was || r.changes != 1 {
		t.Error("değişiklik duyurulmadı")
	}
	r.open()
	if !r.Set() || r.Check("ebeveyn") != nil || r.Check("Ebeveyn") == nil || r.Check("") == nil {
		t.Fatal("saklanan parola")
	}
	var bad *authz.BadPasswordError
	if _, err := r.SetParent("telefon", Change{New: str("yeni-parola"), Current: "x"}); !errors.As(err, &bad) {
		t.Fatalf("yanlış parola: %v", err)
	}
	change(Change{New: str("yeni-parola"), Current: "ebeveyn"}, nil)
	on := true
	r.paired = false
	change(Change{ResetRemote: &on, Current: "yeni-parola"}, ErrNoPhone)
	r.paired = true
	change(Change{ResetRemote: &on, Current: "yeni-parola"}, nil)
	change(with(anne, "baska-parola"), ErrResetRemote)
	if r.paired = false; r.State().ResetRemote { // telefon kalmadı: bilgisayardan sıfırlanabilir
		t.Fatal("telefon yokken yalnız telefondan")
	}
	r.paired = true
	remote := with(anne, "baska-parola")
	remote.Remote = true
	if !change(remote, nil) || r.Check("baska-parola") != nil {
		t.Fatal("telefondan sıfırlama")
	}
	change(Change{New: str(""), Current: "baska-parola"}, nil)
	if p := r.State(); p.Set || p.ResetRemote {
		t.Fatalf("kaldırılan parola: %+v", p)
	}
}

func TestBlankWindowsPassword(t *testing.T) {
	r := newRig(t)
	r.blank = true
	if err := r.ProveShare("telefon", `PC\anne`, ""); !errors.Is(err, authz.ErrBlank) {
		t.Fatalf("parolasız hesap: %v", err)
	}
	pw := "ebeveyn"
	c := Change{New: &pw, Account: `PC\anne`}
	if _, err := r.SetParent("telefon", c); !errors.Is(err, authz.ErrBlank) {
		t.Fatalf("yönetici modu kapalıyken: %v", err)
	}
	c.Admin = true
	if _, err := r.SetParent("telefon", c); err != nil {
		t.Fatal(err)
	}
	if err := r.ProveShare("telefon", "", pw); err != nil {
		t.Fatal(err)
	}
	r.shared[adultSID] = true
	none := ""
	if _, err := r.SetParent("telefon", Change{New: &none, Current: pw}); !errors.Is(err, authz.ErrBlank) || !r.Set() {
		t.Fatalf("ekranı kimse açamayacakken parola kalktı: %v", err)
	}
}

// Ekrandaki parola: ebeveyn parolası yokken ortak hesabı açan Windows hesabınınki, varken yalnız o.
// Ekrandaki yanlış denemeler telefonu kilitlemez.
func TestScreenPassword(t *testing.T) {
	r := newRig(t)
	const screen = "screen:" + kidSID
	if err := r.VerifyScreen(screen, winPassword); err == nil {
		t.Fatal("ekranı açacak hesap yokken açıldı")
	}
	if err := r.ProveShare("telefon", `PC\anne`, winPassword); err != nil {
		t.Fatal(err)
	}
	r.open()
	if err := r.VerifyScreen(screen, winPassword); err != nil {
		t.Fatalf("Windows parolası: %v", err)
	}
	pw := "ebeveyn"
	if _, err := r.SetParent("telefon", Change{New: &pw, Account: `PC\anne`, Password: winPassword}); err != nil {
		t.Fatal(err)
	}
	var bad *authz.BadPasswordError
	if err := r.VerifyScreen(screen, winPassword); !errors.As(err, &bad) {
		t.Fatalf("ebeveyn parolası varken Windows parolası: %v", err)
	}
	for range authz.MaxPasswordAttempts - 1 {
		_ = r.VerifyScreen(screen, "x")
	}
	var locked *authz.LockedOutError
	if err := r.VerifyScreen(screen, pw); !errors.As(err, &locked) {
		t.Fatalf("kilitlenmedi: %v", err)
	}
	if err := r.Prove("telefon", "", pw); err != nil {
		t.Fatalf("ekrandaki denemeler telefonu etkiledi: %v", err)
	}
}

// Sınırlı ve ortak olmayan yönetici yetki veremez.
func TestLimitedAdminCannotProve(t *testing.T) {
	r := newRig(t)
	r.limited[adultSID] = true
	if err := r.Prove("telefon", `PC\anne`, winPassword); err == nil {
		t.Error("sınırlı yönetici kabul edildi")
	}
	r.shared[adultSID] = true
	if err := r.Prove("telefon", `PC\anne`, winPassword); err != nil {
		t.Error(err)
	}
	if err := r.Prove("telefon", `PC\anne`, ""); !errors.Is(err, authz.ErrPasswordRequired) {
		t.Error(err)
	}
}

func TestExportEmpty(t *testing.T) {
	r := newRig(t)
	x, err := Export(r.db)
	if err != nil || len(x.Tables) != 0 || len(x.Sequences) != 2 {
		t.Errorf("%+v %v", x, err)
	}
	if list, err := OldAccounts(r.db); err != nil || len(list) != 0 {
		t.Error(list, err)
	}
}
