package store

import (
	"path/filepath"
	"testing"
	"time"
)

// Misafiri yalnız onu soran yollar görür; süresi dolunca hiçbir yol görmez ve kayıt düşer.
func TestGuestIsHiddenAndExpires(t *testing.T) {
	p := filepath.Join(t.TempDir(), "paired.json")
	s, err := Open(p)
	if err != nil {
		t.Fatal(err)
	}
	now := t0
	s.SetClock(func() time.Time { return now })
	until := t0.Add(time.Hour)
	for _, add := range []error{
		s.Add(Device{ClientID: "ev", Name: "Ev"}, "tam"),
		s.Add(Device{ClientID: "konuk", Name: "Konuk", GuestUntil: &until}, "misafir"),
	} {
		if add != nil {
			t.Fatal(add)
		}
	}
	if _, ok := s.FindByToken("misafir"); ok {
		t.Fatal("misafir tam eşleşmiş sayıldı")
	}
	if d, ok := s.FindSession("misafir"); !ok || !d.Guest() {
		t.Fatalf("misafir bulunamadı: %+v", d)
	}
	if len(s.List()) != 1 || len(s.All()) != 2 {
		t.Fatalf("List %d, All %d", len(s.List()), len(s.All()))
	}
	now = until
	if _, ok := s.FindSession("misafir"); ok {
		t.Fatal("süresi dolan misafir girdi")
	}
	if _, ok := s.ByID("konuk"); ok || len(s.All()) != 1 {
		t.Fatal("süresi dolan misafir listede")
	}
	if err := s.Touch("ev", now); err != nil {
		t.Fatal(err)
	}
	s2, err := Open(p)
	if err != nil {
		t.Fatal(err)
	}
	s2.SetClock(func() time.Time { return t0 }) // dosyadan da silindi: saat geri alınsa da dönmez
	if _, ok := s2.FindSession("misafir"); ok {
		t.Fatal("süresi dolan misafirin kaydı dosyada kaldı")
	}
}

func TestRemoveGuestKeepsPairedDevice(t *testing.T) {
	s, _ := Open(filepath.Join(t.TempDir(), "paired.json"))
	if err := s.Add(Device{ClientID: "c", Name: "Ev"}, "tam"); err != nil {
		t.Fatal(err)
	}
	if ok, err := s.RemoveGuest("c"); ok || err != nil {
		t.Fatal("tam eşleşmiş cihaz misafir diye silindi", err)
	}
}
