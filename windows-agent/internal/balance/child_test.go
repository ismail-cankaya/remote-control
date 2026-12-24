package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

// shareParent ortak hesaba 5 dakika sınır koyar.
func shareParent(t *testing.T) *rig {
	t.Helper()
	r := newRig(t)
	withPasswords(t, r, false)
	r.onScreen(parent)
	if err := r.SetChild(parent, true, "", false); !errors.Is(err, ErrUnknown) {
		t.Fatalf("ortak olmayan hesap: %v", err)
	}
	if err := r.Share("telefon", parent, true, `PC\anne`, winPassword); err != nil {
		t.Fatal(err)
	}
	if err := r.Save(context.Background(), parent, "", 5, ActionDim); err != nil {
		t.Fatal(err)
	}
	return r
}

func TestChildMode(t *testing.T) {
	r := shareParent(t)
	if err := r.SetChild(parent, true, "", false); !errors.Is(err, ErrInvalid) {
		t.Fatalf("özellik kapalıyken: %v", err)
	}
	must := func(err error) {
		t.Helper()
		if err != nil {
			t.Fatal(err)
		}
	}
	must(r.SetChildOnly(parent, true))
	used := r.of(parent).Used
	r.run(20 * time.Minute)
	if st := r.of(parent); st.Used != used || st.Now.Reason != NowParent || r.shade != nil {
		t.Fatalf("ebeveyn sayıldı: %+v", st)
	}
	must(r.SetChild("", true, "", false)) // tepsi: ekrandaki hesap
	if r.kinds(EventChildOn) != 1 {
		t.Fatal("açma günlüğe yazılmalı")
	}
	r.open() // yeniden başlatma çocuk kipini kapatmaz
	withPasswords(t, r, false)
	if r.Child(parent) != ChildOn {
		t.Fatal("durum saklanmadı")
	}
	r.run(7 * time.Minute)
	if r.shade == nil {
		t.Fatal("çocuğun süresi işlemedi")
	}
	// Kararan ekranda "Ben kullanıyorum" kipi kapatır; boşta kalma onu geri açmaz.
	r.input(ShadeInput{Password: winPassword}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceParent}, PadDone)
	used = r.of(parent).Used
	r.act.Idle = time.Hour
	r.run(parentIdle + time.Minute)
	r.act.Idle = 0
	r.run(5 * time.Minute)
	if st := r.of(parent); r.shade != nil || st.Child != ChildOff || st.Used != used {
		t.Fatalf("ebeveyn kullanırken: %+v", st)
	}
	// Çocuk yeniden: süre dolu olduğu için önce uyarı, sonra karartma.
	must(r.SetChild(parent, true, "", false))
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("uyarısız karardı")
	}
	r.run(Grace + tickEvery)
	if r.shade == nil {
		t.Fatal("dolmuş süre uygulanmadı")
	}
	must(r.SetChild(parent, false, "", false))
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("kapatınca karartma kalkmalı")
	}
	must(r.SetChildOnly(parent, false))
	r.run(2 * time.Minute)
	if r.shade == nil {
		t.Fatal("özellik kapanınca süre hep işler")
	}
}

func TestUnshareEndsChildMode(t *testing.T) {
	r := shareParent(t)
	if err := r.SetChildOnly(parent, true); err != nil {
		t.Fatal(err)
	}
	if err := r.Remove(parent, r.of(parent).Rules[0].ID); err != nil {
		t.Fatal(err)
	}
	if err := r.Share("telefon", parent, false, "", ""); err != nil {
		t.Fatal(err)
	}
	r.open()
	if r.accounts[parent].child != ChildAlways {
		t.Fatal("ortaklık kalkınca kip de kalkmalı")
	}
}
