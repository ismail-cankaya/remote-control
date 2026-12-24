package balance

import (
	"errors"
	"testing"
	"time"
)

func (r *rig) told() (out []string) {
	for _, n := range r.notices {
		out = append(out, n.Kind)
	}
	return out
}

func TestEyeAndBreakReminder(t *testing.T) {
	r := newRig(t)
	for _, b := range []Breaks{{Every: 5, Length: 5}, {Every: 30}, {Force: true}, {Every: 30, Length: 90}} {
		if err := r.SetBreaks(kid, b); !errors.Is(err, ErrInvalid) {
			t.Errorf("%+v: %v", b, err)
		}
	}
	if err := r.SetBreaks(kid, Breaks{Eyes: true, Every: 45, Length: 5}); err != nil {
		t.Fatal(err)
	}
	if r.of(kid).Limited {
		t.Error("hatırlatma sınır değildir")
	}
	r.open()
	r.notices = nil
	r.run(19 * time.Minute)
	if len(r.notices) != 0 {
		t.Fatalf("erken: %v", r.told())
	}
	r.run(2 * time.Minute)
	if k := r.told(); len(k) != 1 || k[0] != NoticeEyes {
		t.Fatalf("20. dakika: %v", k)
	}
	r.run(25 * time.Minute)
	if k := r.told(); len(k) != 3 || k[2] != NoticeBreak || r.shade != nil {
		t.Fatalf("45. dakika: %v %+v", k, r.shade)
	}
	// Mola verilince sayaç baştan başlar.
	r.notices = nil
	r.run(18 * time.Minute)
	r.act.Idle = 10 * time.Minute
	r.run(6 * time.Minute)
	r.act.Idle = 0
	r.run(19 * time.Minute)
	if len(r.notices) != 0 {
		t.Errorf("dinlendikten sonra: %v", r.told())
	}
	// Film izlemek de ekran başında olmaktır.
	r.act.Idle, r.act.Sound = time.Hour, true
	r.run(2 * time.Minute)
	if k := r.told(); len(k) != 1 || k[0] != NoticeEyes {
		t.Errorf("film: %v", k)
	}
}

func TestForcedBreak(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("aile1234")
	if err := r.SetBreaks(kid, Breaks{Every: 30, Length: 10, Force: true}); err != nil {
		t.Fatal(err)
	}
	if !r.of(kid).Limited {
		t.Error("zorunlu mola sınırdır")
	}
	r.notices = nil
	r.run(29*time.Minute + tickEvery)
	if k := r.told(); len(k) != 1 || k[0] != NoticeBreakSoon || r.shade != nil {
		t.Fatalf("önceden uyarı: %v %+v", k, r.shade)
	}
	r.run(time.Minute + 2*tickEvery)
	if r.shade == nil || !r.shade.Break || r.shade.Password != PasswordParent || r.shade.Until == "" {
		t.Fatalf("mola %+v", r.shade)
	}
	if st := r.of(kid); st.Now.Reason != NowBreak {
		t.Errorf("durum %+v", st.Now)
	}
	used := r.of(kid).Used
	r.setLocked(1, true) // kilitlemek molayı kısaltmaz
	r.run(3 * time.Minute)
	r.setLocked(1, false)
	r.run(5 * time.Minute)
	if r.shade == nil || !r.shade.Break {
		t.Fatal("mola erken bitti")
	}
	if d := r.of(kid).Used - used; d > 2*tickEvery {
		t.Errorf("molada %v sayıldı", d)
	}
	r.run(3 * time.Minute)
	if r.shade != nil {
		t.Fatalf("mola bitmedi %+v", r.shade)
	}
	r.run(28 * time.Minute)
	if r.shade != nil {
		t.Error("ikinci mola erken")
	}
	r.run(3 * time.Minute)
	if r.shade == nil {
		t.Fatal("ikinci mola gelmedi")
	}
	// Parola molayı kaldırır ve yarım saat yenisini vermez.
	r.input(ShadeInput{Password: "aile1234"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHalfHour}, PadDone)
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatalf("parola molayı kaldırmadı %+v", r.shade)
	}
	r.run(29 * time.Minute)
	if r.shade != nil {
		t.Error("ertelenen mola erken")
	}
	r.run(3 * time.Minute)
	if r.shade == nil {
		t.Error("erteleme bitince mola gelmedi")
	}
	if err := r.SetBreaks(kid, Breaks{}); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade != nil || r.of(kid).Limited {
		t.Error("kapatılınca kalkmadı")
	}
}
