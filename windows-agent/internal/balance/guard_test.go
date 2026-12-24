package balance

import (
	"context"
	"slices"
	"testing"
	"time"
)

func (r *rig) eventsOf(kind string) (out []Event) {
	r.eventMu.Lock()
	defer r.eventMu.Unlock()
	for _, x := range r.events {
		if x.Kind == kind {
			out = append(out, x)
		}
	}
	return out
}

func TestOffTime(t *testing.T) {
	r := newRig(t)
	if err := r.Save(context.Background(), kid, "", 60, ActionDim); err != nil {
		t.Fatal(err)
	}
	r.run(2 * time.Minute)
	restart := func(awake, asleep time.Duration) int {
		r.wall, r.up, r.awake = r.wall.Add(awake+asleep), r.up+awake+asleep, r.awake+awake
		n := len(r.eventsOf(EventOff))
		r.open()
		r.run(tickEvery)
		return len(r.eventsOf(EventOff)) - n
	}
	if restart(time.Minute, 0) != 0 {
		t.Error("güncelleme kadar kısa kapanma bildirildi")
	}
	if restart(0, 8*time.Hour) != 0 {
		t.Error("uykuda geçen süre kapalı sayıldı")
	}
	if restart(12*time.Minute, time.Hour) != 1 {
		t.Fatal("kapalı kalma bildirilmedi")
	}
	if off := r.eventsOf(EventOff)[0].Off; off < 12*time.Minute || off > 13*time.Minute {
		t.Errorf("süre %v", off)
	}
	// Bilgisayar gece kapalıydı: hizmet açılıştan bir dakika sonra çalıştı.
	r.wall, r.up, r.awake = r.wall.Add(10*time.Hour), time.Minute, time.Minute
	r.open()
	r.run(tickEvery)
	if n := len(r.eventsOf(EventOff)); n != 1 {
		t.Errorf("kapalı bilgisayar hizmetin kapalı kalması sayıldı: %d", n)
	}
	// Açılıştan 40 dakika sonra başladı.
	r.wall, r.up, r.awake = r.wall.Add(10*time.Hour), 40*time.Minute, 40*time.Minute
	r.open()
	r.run(tickEvery)
	if l := r.eventsOf(EventOff); len(l) != 2 || l[1].Off != 40*time.Minute {
		t.Errorf("açılıştan sonraki boşluk: %v", l)
	}
}

func TestNewAccountAndDoors(t *testing.T) {
	r := newRig(t)
	list := []Account{{SID: kid, Name: `PC\cocuk`}, {SID: parent, Name: `PC\anne`, Admin: true}}
	r.o.Accounts = func() ([]Account, error) { return list, nil }
	asks := false
	r.o.AsksPassword = func() bool { return asks }
	r.run(tickEvery)
	if d, _ := r.Doors(); d != nil {
		t.Errorf("sınır yokken kapı: %v", d)
	}
	if err := r.Save(context.Background(), kid, "", 60, ActionDim); err != nil {
		t.Fatal(err)
	}
	list = append(list, Account{SID: "S-3", Name: `PC\yeni`})
	r.run(3 * time.Minute)
	if l := r.eventsOf(EventNewAccount); len(l) != 1 || l[0].Account != `PC\yeni` {
		t.Fatalf("yeni hesap: %v", l)
	}
	if d, _ := r.Doors(); !slices.Equal(d, []Door{{DoorUnlimited, `PC\yeni`}}) {
		t.Errorf("kapılar %v", d)
	}
	list[0].Admin = true
	want := []Door{{DoorAdmin, `PC\cocuk`}, {DoorUnlimited, `PC\yeni`}, {Kind: DoorUAC}}
	if d, _ := r.Doors(); !slices.Equal(d, want) {
		t.Errorf("yönetici çocuk %v", d)
	}
	asks = true
	if d, _ := r.Doors(); len(d) != 2 {
		t.Errorf("izin şifre soruyor %v", d)
	}
}
