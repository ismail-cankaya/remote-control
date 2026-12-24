package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestPause(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	if err := r.Pause(kid, true); !errors.Is(err, ErrUnknown) {
		t.Fatalf("sınırsız hesapta ara: %v", err)
	}
	if err := r.Save(context.Background(), kid, "", 60, ActionWarn); err != nil {
		t.Fatal(err)
	}
	r.set("aile1234")
	r.run(time.Minute)
	if err := r.Pause(kid, true); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade == nil || !r.shade.Paused || r.shade.Password != PasswordParent {
		t.Fatalf("ekran kararmadı %+v", r.shade)
	}
	used := r.of(kid).Used
	r.open() // yeniden açılışta da sürer
	withPasswords(t, r, false)
	r.run(time.Minute)
	if st := r.of(kid); r.shade == nil || st.Used-used > 2*tickEvery || !st.Paused || st.Now.Reason != NowPaused {
		t.Fatalf("ara sürmeli, süre sayılmamalı %+v", st)
	}
	if err := r.Pause(kid, false); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade != nil || r.of(kid).Paused {
		t.Fatal("devam etmedi")
	}
	// Ekranda parolayla da biter.
	if err := r.Pause(kid, true); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	r.input(ShadeInput{Password: "aile1234"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHalfHour}, PadDone)
	r.run(tickEvery)
	if r.shade != nil || r.of(kid).Paused {
		t.Fatal("parola arayı bitirmeli")
	}
	// Unutulan ara gün değişince biter.
	if err := r.Pause(kid, true); err != nil {
		t.Fatal(err)
	}
	r.run(24 * time.Hour)
	if r.shade != nil || r.of(kid).Paused {
		t.Fatal("ara ertesi güne kaldı")
	}
}

func TestGive(t *testing.T) {
	r := newRig(t)
	id := r.limit(5, ActionDim)
	r.run(7 * time.Minute)
	if r.shade == nil {
		t.Fatal("süre dolmalı")
	}
	for name, err := range map[string]error{"0 dakika": r.Give(kid, 0, 0), "20 dakika": r.Give(kid, 0, 20)} {
		if !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if err := r.Give(parent, 0, 30); !errors.Is(err, ErrUnknown) {
		t.Errorf("sınırsız hesap: %v", err)
	}
	if err := r.Give(kid, 0, 30); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	st := r.of(kid).Rules[0]
	if r.shade != nil || st.ID != id || st.Remaining < 29*time.Minute || st.Remaining > 30*time.Minute {
		t.Fatalf("30 dakika verilmeli %+v", st.Verdict)
	}
	if n := r.notices[len(r.notices)-1]; n.Kind != NoticeGranted {
		t.Errorf("çocuğa söylenmedi %+v", n)
	}
	// Süre bitmeden de eklenir.
	if err := r.Give(kid, id, 15); err != nil {
		t.Fatal(err)
	}
	if left := r.of(kid).Rules[0].Remaining; left < 44*time.Minute {
		t.Errorf("üstüne eklenmedi %v", left)
	}
}
