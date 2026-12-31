package authz

import (
	"context"
	"errors"
	"testing"
)

// Anahtar yalnız onu tanıtan parolanın bugün geçeceği yerde geçer (ADR-0114).
func TestKeyGrade(t *testing.T) {
	for _, c := range []struct {
		name   string
		grant  Grant
		need   bool
		locked bool
		method string
		user   string
		want   bool
	}{
		{"kendi parolası", Grant{GradeUser, `PC\ismail`}, false, false, "password", `PC\ismail`, true},
		{"ekranda başkası", Grant{GradeUser, `PC\ismail`}, false, false, "password", `PC\kardes`, false},
		{"oturum yok", Grant{GradeUser, `PC\ismail`}, false, false, "password", "", false},
		{"sınır sonradan kondu", Grant{GradeUser, `PC\ismail`}, true, false, "password", `PC\ismail`, false},
		{"yönetici hesabı", Grant{GradeAdmin, "sid"}, true, false, "password", "", true},
		{"ebeveyn", Grant{Grade: GradeParent}, true, false, "password", "", true},
		{"kilitli, yönetici yetmez", Grant{GradeAdmin, "sid"}, true, true, "password", `PC\ismail`, false},
		{"kilitli, ebeveyn", Grant{Grade: GradeParent}, false, true, "password", `PC\ismail`, true},
		{"bilgisayarda onay", Grant{Grade: GradeParent}, false, false, "prompt", `PC\ismail`, false},
		{"bilgisayarda onay ama sınır var", Grant{GradeAdmin, "sid"}, true, false, "prompt", `PC\ismail`, true},
		{"anahtar yok", Grant{}, false, false, "password", `PC\ismail`, false},
	} {
		t.Run(c.name, func(t *testing.T) {
			r := newRig(t)
			r.need, r.method, r.user = c.need, c.method, c.user
			r.o.Key = func(string) Grant { return c.grant }
			r.o.LockedBy = func(string) (string, bool) { return "baba", c.locked }
			if got := r.KeyUsable(phone.ID); got != c.want {
				t.Errorf("geçerli %v", got)
			}
			_, err := r.BeginKey(context.Background(), phone, func() error { return nil }, 0)
			if (err == nil) != c.want || err != nil && !errors.Is(err, ErrSignature) {
				t.Errorf("açılış %v", err)
			}
			if r.Active(phone.ID) != c.want {
				t.Error("Yönetici Modu beklenen durumda değil")
			}
			if r.SessionGrant(phone.ID) != (Grant{}) {
				t.Error("anahtarla açılan yetki yeni anahtar tanıtabiliyor")
			}
			// Parmak iziyle açılan yetki kilit konunca yalnız ebeveyn anahtarıyla sürer.
			r.o.LockedBy = func(string) (string, bool) { return "baba", true }
			r.EndLocked()
			if want := c.want && c.grant.Grade == GradeParent; r.Active(phone.ID) != want {
				t.Errorf("kilitten sonra açık: %v", !want)
			}
		})
	}
}

func TestKeyBadSignature(t *testing.T) {
	r := newRig(t)
	r.o.Key = func(string) Grant { return Grant{Grade: GradeParent} }
	if _, err := r.BeginKey(context.Background(), phone, func() error { return ErrSignature }, 0); !errors.Is(err, ErrSignature) {
		t.Fatalf("hata %v", err)
	}
	if r.Active(phone.ID) || r.log("elevation.begin", "denied") != 1 {
		t.Error("yanlış imza geçti ya da günlüğe yazılmadı")
	}
}

func TestProve(t *testing.T) {
	ctx := context.Background()
	r := newRig(t)
	r.o.Parent = func(p string) error {
		if p != "ebeveyn" {
			return errors.New("yanlış")
		}
		return nil
	}
	set := false
	r.o.ParentSet = func() bool { return set }
	prove := func(account, password string, want Grant, wantErr error) {
		t.Helper()
		g, err := r.Prove(ctx, phone, "elevation.key", account, password)
		var bad *BadPasswordError
		if wantErr == nil && (err != nil || g != want) {
			t.Errorf("%q %q: %+v %v", account, password, g, err)
		}
		if wantErr != nil && !errors.Is(err, wantErr) && !(errors.As(wantErr, &bad) && errors.As(err, &bad)) {
			t.Errorf("%q %q: hata %v", account, password, err)
		}
	}
	prove("", secret, Grant{GradeUser, `PC\ismail`}, nil)
	prove(adminUser, secret, Grant{GradeAdmin, "sid-anne"}, nil)
	prove("", "", Grant{}, ErrPasswordRequired)
	prove("", "yok", Grant{}, &BadPasswordError{})
	set = true
	prove("", "ebeveyn", Grant{Grade: GradeParent}, nil)
	prove("", secret, Grant{GradeUser, `PC\ismail`}, nil)
	r.need = true
	prove("", secret, Grant{}, &BadPasswordError{}) // sınır varken kendi parolası geçmez
	prove("", "ebeveyn", Grant{Grade: GradeParent}, nil)
	set = false
	prove("", secret, Grant{}, ErrAccountRequired)
	r.o.LockedBy = func(string) (string, bool) { return "baba", true }
	prove(adminUser, secret, Grant{}, ErrLocked)
	if r.Active(phone.ID) {
		t.Error("kanıt Yönetici Modu'nu açtı")
	}
	r.o.LockedBy = nil
	for range MaxPasswordAttempts {
		_, _ = r.Prove(ctx, phone, "elevation.key", adminUser, "yok")
	}
	var lo *LockedOutError
	if _, err := r.Prove(ctx, phone, "elevation.key", adminUser, secret); !errors.As(err, &lo) {
		t.Errorf("deneme sınırı yok: %v", err)
	}
}
