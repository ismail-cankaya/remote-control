package balance

import (
	"errors"
	"testing"
	"time"
)

func TestDim(t *testing.T) {
	r := newRig(t)
	r.limit(5, ActionDim)
	r.run(4*time.Minute + 50*time.Second)
	if r.shade != nil {
		t.Fatal("süre dolmadan karardı")
	}
	r.run(20 * time.Second)
	if r.shade == nil || r.shade.Minutes != 5 || r.shade.App != "" || r.locks != 0 {
		t.Fatalf("karartma %v, kilit %d", r.shade, r.locks)
	}
	used := r.of(kid).Used
	r.run(time.Hour)
	if got := r.of(kid).Used; got != used {
		t.Errorf("karartılmış ekranda süre sayıldı: %v → %v", used, got)
	}
	// Bugün uygulama: hemen açılır.
	if err := r.Skip(kid, r.of(kid).Rules[0].ID, true); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("karartma kalkmadı")
	}
	_ = r.Skip(kid, r.of(kid).Rules[0].ID, false)
	r.run(2 * time.Minute)
	if r.shade == nil {
		t.Fatal("yeniden kararmadı")
	}
	// Kilitliyken kalkar, açılınca 60 saniye verilir.
	r.setLocked(1, true)
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("kilitli ekranda karartma")
	}
	r.setLocked(1, false)
	r.run(30 * time.Second)
	if r.shade != nil {
		t.Fatal("kilit açılınca süre verilmedi")
	}
	r.run(time.Minute)
	if r.shade == nil {
		t.Fatal("kilitten sonra kararmadı")
	}
	r.sessions = nil
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("oturum gidince karartma kaldı")
	}
}

func TestDimEndsWithDay(t *testing.T) {
	r := newRig(t) // 12:00, TR
	r.limit(5, ActionDim)
	r.run(7 * time.Minute)
	if r.shade == nil {
		t.Fatal("kararmadı")
	}
	r.run(12 * time.Hour)
	if r.shade == nil { // yeni günün 5 dakikası da bitti
		t.Fatal("yeni günde sınır uygulanmadı")
	}
	if u := r.of(kid).Used; u > 7*time.Minute {
		t.Fatalf("yeni gün %v", u)
	}
}

func TestDimAppOnlyInFront(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{game.Keys[0]: game}
	r.front(game)
	r.saveApp(game.Keys[0], 1, ActionDim)
	r.run(3 * time.Minute)
	if r.shade == nil || r.shade.App != game.Name {
		t.Fatalf("karartma %v", r.shade)
	}
	r.front(browser)
	r.run(tickEvery)
	if r.shade != nil {
		t.Fatal("başka uygulamada karartma sürdü")
	}
	r.front(game)
	r.run(tickEvery)
	if r.shade == nil {
		t.Fatal("dönünce kararmadı")
	}
}

func TestDimFailsToLock(t *testing.T) {
	r := newRig(t)
	r.limit(1, ActionDim)
	r.shadeErr = errors.New("yok")
	r.run(3 * time.Minute)
	if r.locks == 0 {
		t.Fatal("karartılamayan ekran kilitlenmedi")
	}
}

func TestSleep(t *testing.T) {
	r := newRig(t)
	r.limit(1, ActionSleep)
	r.run(time.Minute + 5*time.Second)
	if r.sleeps != 1 || r.locks != 0 {
		t.Fatalf("uyku %d, kilit %d", r.sleeps, r.locks)
	}
	// Uyandı: 60 saniye sonra yeniden uyur.
	r.wall, r.up = r.wall.Add(10*time.Second), r.up+10*time.Second
	r.run(45 * time.Second)
	if r.sleeps != 1 || r.locks != 0 {
		t.Fatalf("uyanınca süre verilmedi: %d, %d", r.sleeps, r.locks)
	}
	r.run(20 * time.Second)
	if r.sleeps != 2 {
		t.Fatalf("yeniden uyumadı: %d", r.sleeps)
	}
	r.run(sleepWait + tickEvery) // uyku gelmedi
	if r.locks != 1 {
		t.Fatalf("uyumayan bilgisayar kilitlenmedi: %d", r.locks)
	}
}

func TestSleepFailsToLock(t *testing.T) {
	r := newRig(t)
	r.limit(1, ActionSleep)
	r.sleepErr = errors.New("yok")
	r.run(2*time.Minute + 5*time.Second)
	if r.locks != 1 {
		t.Fatalf("kilit %d", r.locks)
	}
}

func TestLockBeatsOtherActions(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{game.Keys[0]: game}
	r.front(game)
	r.limit(1, ActionSleep)
	r.saveApp(game.Keys[0], 1, ActionLock)
	r.run(2*time.Minute + 5*time.Second)
	if r.locks != 1 || r.sleeps != 0 {
		t.Fatalf("kilit %d, uyku %d", r.locks, r.sleeps)
	}
}

// Yardımcı kapatılınca öndeki uygulamayı SYSTEM süreci söyler.
func TestFrontWithoutHelper(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{game.Keys[0]: game}
	r.front(game)
	r.saveApp(game.Keys[0], 60, ActionLock)
	r.run(time.Minute)
	r.helper = false
	r.raw = func() (*App, bool) { return nil, true } // masaüstü
	r.run(10 * time.Minute)
	if u := r.of(kid).Rules[0]; u.Remaining < 58*time.Minute {
		t.Fatalf("masaüstü oyuna yazıldı: %v", u.Remaining)
	}
	r.raw = func() (*App, bool) { return &App{Keys: game.Keys[len(game.Keys)-1:], Name: "dosya"}, true }
	r.run(10 * time.Minute)
	st := r.of(kid)
	if st.Rules[0].Remaining > 49*time.Minute {
		t.Fatalf("oyun sayılmadı: %v", st.Rules[0].Remaining)
	}
	for _, a := range st.Apps {
		if a.Name == "dosya" {
			t.Fatal("bilinen uygulamanın adı değişti")
		}
	}
}
