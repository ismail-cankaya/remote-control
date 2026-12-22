package sas

import (
	"errors"
	"testing"
)

type fakePolicy struct {
	v      uint32
	setErr error
	sets   int
}

func (p *fakePolicy) Get() (uint32, error) { return p.v, nil }
func (p *fakePolicy) Set(v uint32) error {
	if p.setErr != nil {
		return p.setErr
	}
	p.sets++
	p.v = v
	return nil
}

func TestApply(t *testing.T) {
	cases := []struct {
		name           string
		v              uint32
		allow, touched bool
		want           uint32
		wantTouched    bool
	}{
		{"kapalı ilke açılır", 0, true, false, 1, true},
		{"erişilebilirlik biti korunur", 2, true, false, 3, true},
		{"zaten açık: bizim değil", 1, true, false, 1, false},
		{"bizim açtığımız kapanır", 3, false, true, 2, false},
		{"başkasının açtığı kapanmaz", 1, false, false, 1, false},
		{"açık ve bizim: değişmez", 3, true, true, 3, true},
		{"dışarıdan sıfırlanmış: yeniden açılır", 0, true, true, 1, true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			p := &fakePolicy{v: c.v}
			touched, err := Apply(p, c.allow, c.touched)
			if err != nil || p.v != c.want || touched != c.wantTouched {
				t.Fatalf("ilke=%d touched=%v err=%v, want %d %v", p.v, touched, err, c.want, c.wantTouched)
			}
			if c.v == c.want && p.sets != 0 {
				t.Error("gereksiz yazma")
			}
		})
	}
}

type fakeStore struct {
	allow, touched       bool
	allowErr, touchedErr error
}

func (s *fakeStore) AllowSas() bool   { return s.allow }
func (s *fakeStore) SasTouched() bool { return s.touched }
func (s *fakeStore) SetAllowSas(v bool) error {
	if s.allowErr != nil {
		return s.allowErr
	}
	s.allow = v
	return nil
}
func (s *fakeStore) SetSasTouched(v bool) error {
	if s.touchedErr != nil {
		return s.touchedErr
	}
	s.touched = v
	return nil
}

func TestSetAllowOnOff(t *testing.T) {
	s, p := &fakeStore{}, &fakePolicy{v: 2}
	if err := SetAllow(s, p, true); err != nil || !s.allow || !s.touched || p.v != 3 {
		t.Fatalf("aç: %+v ilke=%d err=%v", s, p.v, err)
	}
	if err := SetAllow(s, p, false); err != nil || s.allow || s.touched || p.v != 2 {
		t.Fatalf("kapat: %+v ilke=%d err=%v", s, p.v, err)
	}
}

// İlke ya da ayar yazılamazsa ikisi de eski halinde kalır.
func TestSetAllowFailureLeavesNothingChanged(t *testing.T) {
	boom := errors.New("yazılamadı")
	for name, f := range map[string]func(*fakeStore, *fakePolicy){
		"ilke":   func(_ *fakeStore, p *fakePolicy) { p.setErr = boom },
		"ayar":   func(s *fakeStore, _ *fakePolicy) { s.allowErr = boom },
		"işaret": func(s *fakeStore, _ *fakePolicy) { s.touchedErr = boom },
	} {
		t.Run(name, func(t *testing.T) {
			s, p := &fakeStore{}, &fakePolicy{v: 2}
			f(s, p)
			if err := SetAllow(s, p, true); !errors.Is(err, boom) {
				t.Fatalf("err = %v", err)
			}
			if s.allow || s.touched || p.v != 2 {
				t.Fatalf("değişti: %+v ilke=%d", s, p.v)
			}
		})
	}
}

// Kaldırmada yalnız bizim bit silinir; izin kalır, sonraki kurulum Sync ile geri açar.
func TestCleanupThenSyncRestores(t *testing.T) {
	s, p := &fakeStore{allow: true, touched: true}, &fakePolicy{v: 3}
	if err := Cleanup(s, p); err != nil || p.v != 2 || !s.allow || s.touched {
		t.Fatalf("temizlik: %+v ilke=%d err=%v", s, p.v, err)
	}
	if err := Sync(s, p); err != nil || p.v != 3 || !s.touched {
		t.Fatalf("sync: %+v ilke=%d err=%v", s, p.v, err)
	}
}
