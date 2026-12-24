package balance

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

var (
	game    = App{Keys: []string{"steam:42", "file:||game.exe"}, Name: "Oyun"}
	browser = App{Keys: []string{"start:Chrome", "file:google|chrome|chrome.exe"}, Name: "Chrome"}
	copied  = App{Keys: []string{"file:google|chrome|chrome.exe"}, Name: "Google Chrome"} // adı değişmiş kopya
)

func (r *rig) front(a App) { r.act.App = &a }

func (r *rig) saveApp(app string, minutes int, action string) int64 {
	r.t.Helper()
	if err := r.Save(context.Background(), kid, app, minutes, action); err != nil {
		r.t.Fatal(err)
	}
	var id int64
	for _, x := range r.of(kid).Rules {
		id = max(id, x.ID)
	}
	return id
}

func (r *rig) appUse(want map[string]time.Duration) {
	r.t.Helper()
	got, sum := map[string]time.Duration{}, time.Duration(0)
	st := r.of(kid)
	for _, a := range st.Apps {
		got[a.Name] = a.Used
		sum += a.Used
	}
	for k, v := range want {
		if got[k] != v {
			r.t.Errorf("%s %v, beklenen %v (%v)", k, got[k], v, got)
		}
	}
	if len(got) != len(want) || sum > st.Used {
		r.t.Errorf("uygulamalar %v, bilgisayar %v", got, st.Used)
	}
}

func TestAppsCountedInFront(t *testing.T) {
	r := newRig(t)
	r.front(game)
	r.run(10 * time.Minute)
	r.front(browser)
	r.run(5 * time.Minute)
	r.act.App = nil // masaüstü
	r.run(3 * time.Minute)
	r.front(game)
	r.act.Idle = time.Hour // dokunulmuyor
	r.run(20 * time.Minute)
	r.act.Idle = 0
	r.helper = false // yardımcı kapalı: son uygulama sürer
	r.run(2 * time.Minute)
	r.used(kid, 20*time.Minute)
	r.appUse(map[string]time.Duration{"Oyun": 12 * time.Minute, "Chrome": 5 * time.Minute})

	// Yeniden başlayınca adlar ve süreler durur.
	r.mu.Lock()
	r.flushAll()
	r.mu.Unlock()
	r.open()
	r.appUse(map[string]time.Duration{"Oyun": 12 * time.Minute, "Chrome": 5 * time.Minute})
}

func TestAppLimitOnlyInFront(t *testing.T) {
	r := newRig(t)
	r.front(game)
	r.run(10 * time.Minute)
	r.saveApp("steam:42", 20, ActionLock) // önceki süre sayılır
	r.run(time.Minute)
	if len(r.notices) != 1 || r.notices[0].App != "Oyun" || r.notices[0].Kind != NoticeSoon {
		t.Fatalf("uyarılar %+v", r.notices)
	}
	r.run(8*time.Minute + 30*time.Second)
	r.front(browser)
	r.run(10 * time.Minute)
	if r.locks != 0 {
		t.Fatal("başka uygulamadayken kilitlendi")
	}
	r.front(game)
	r.run(3 * time.Minute) // sınır 30 sn sonra dolar; uyarıdan 60 sn sonra kilit
	if r.locks != 1 || len(r.events) != 1 || r.events[0].App != "Oyun" {
		t.Fatalf("kilit %d, olaylar %+v", r.locks, r.events)
	}
	// Kilit açılınca uygulamayı kapatacak 60 saniye vardır.
	n := len(r.notices)
	r.setLocked(1, false)
	r.run(50 * time.Second)
	if r.locks != 1 || len(r.notices) != n+1 || r.notices[n].Kind != NoticeOver || r.notices[n].In != time.Minute {
		t.Fatalf("kilit %d, uyarı %+v", r.locks, r.notices[n:])
	}
	r.front(browser)
	r.run(30 * time.Minute)
	if r.locks != 1 {
		t.Fatal("uygulama kapandığı hâlde kilitlendi")
	}
}

// Uygulamalar arasında gidip gelmek 60 saniyeyi baştan başlatmaz.
func TestAppSwitchingDoesNotResetGrace(t *testing.T) {
	r := newRig(t)
	r.saveApp2(game, 1)
	r.front(game)
	r.run(time.Minute + 5*time.Second)
	for range 6 {
		r.front(browser)
		r.run(30 * time.Second)
		r.front(game)
		r.run(20 * time.Second)
	}
	if r.locks == 0 {
		t.Fatal("geçiş yaparak sınır aşıldı")
	}
}

func (r *rig) saveApp2(a App, minutes int) {
	r.t.Helper()
	r.listed = map[string]App{a.Keys[0]: a}
	r.saveApp(a.Keys[0], minutes, ActionLock)
}

func TestRenamedCopyHitsLimit(t *testing.T) {
	r := newRig(t)
	r.saveApp2(browser, 5)
	r.front(browser)
	r.run(3 * time.Minute)
	r.front(copied)
	r.run(4 * time.Minute)
	if r.locks != 1 {
		t.Fatal("adı değişmiş kopya sınıra takılmadı")
	}
	st := r.of(kid)
	if len(st.Apps) != 1 || st.Apps[0].Name != "Chrome" || st.Rules[0].Remaining != 0 {
		t.Fatalf("%+v", st)
	}
}

// Listedeki kimlik ile çalışan programın adı yalnız ikinci adla örtüşüyor (ör. Squirrel).
func TestLimitByAlias(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{"start:Discord": {Keys: []string{"start:Discord", "file:update.exe"}, Name: "Discord"}}
	r.saveApp("start:Discord", 10, ActionLock)
	r.front(App{Keys: []string{"file:discord.exe", "start:Discord"}, Name: "Discord"})
	r.run(12 * time.Minute)
	if r.locks != 1 {
		t.Fatal("ikinci addan tanınmadı")
	}
	r.appUse(map[string]time.Duration{"Discord": r.of(kid).Used})
}

func TestAppAndComputerLimitTogether(t *testing.T) {
	r := newRig(t)
	r.limit(30, ActionLock)
	r.saveApp2(game, 60)
	r.front(game)
	r.run(31*time.Minute + 5*time.Second)
	if r.locks != 1 || r.events[0].App != "" {
		t.Fatalf("önce dolan bilgisayar sınırı uygulanmadı: %d %+v", r.locks, r.events)
	}
	st := r.of(kid)
	if len(st.Rules) != 2 {
		t.Fatalf("kurallar %+v", st.Rules)
	}
	// Aynı uygulama başka addan seçilince ikinci kural açılmaz.
	r.listed = map[string]App{"start:kisayol": {Keys: []string{"start:kisayol", "steam:42"}, Name: "Kısayol"}}
	r.saveApp("start:kisayol", 45, ActionWarn)
	st = r.of(kid)
	i := slices.IndexFunc(st.Rules, func(x RuleState) bool { return !x.whole() })
	if len(st.Rules) != 2 || st.Rules[i].Minutes != 45 || st.Rules[i].App.Keys[0] != "steam:42" ||
		st.Rules[i].Remaining != 45*time.Minute-st.Apps[0].Used {
		t.Fatalf("kurallar %+v", st.Rules)
	}
	// Bilgisayar sınırı kalkınca uygulamanınki durur.
	for _, x := range st.Rules {
		if x.whole() {
			if err := r.Remove(kid, x.ID); err != nil {
				t.Fatal(err)
			}
		}
	}
	if st = r.of(kid); len(st.Rules) != 1 || !r.AnyLimits() {
		t.Fatalf("%+v", st.Rules)
	}
}

func TestAppNoticeUrgency(t *testing.T) {
	r := newRig(t)
	r.limit(12, ActionLock)
	r.saveApp2(game, 1)
	r.front(game)
	r.run(time.Minute + 55*time.Second)
	last := r.notices[len(r.notices)-1]
	if last.App != "Oyun" || last.Kind != NoticeOver {
		t.Fatalf("%+v", r.notices)
	}
}

func TestAppRuleErrorsAndPersistence(t *testing.T) {
	r := newRig(t)
	ctx := context.Background()
	if err := r.Save(ctx, kid, "yok", 10, ActionLock); !errors.Is(err, ErrNoApp) {
		t.Fatal(err)
	}
	r.saveApp2(browser, 10)
	r.front(browser)
	r.run(4 * time.Minute)
	r.mu.Lock()
	r.flushAll()
	r.mu.Unlock()
	r.open()
	st := r.of(kid)
	if len(st.Rules) != 1 || !slices.Equal(st.Rules[0].App.Keys, browser.Keys) || st.Rules[0].Remaining != 6*time.Minute {
		t.Fatalf("%+v", st.Rules)
	}
	// Ertesi gün sıfırdan başlar.
	r.wall = r.wall.Add(24 * time.Hour)
	r.up += 24 * time.Hour
	r.tick(ctx)
	if st = r.of(kid); len(st.Apps) != 0 || st.Rules[0].Remaining != 10*time.Minute {
		t.Fatalf("%+v", st)
	}
}

// Saat geri alınınca ileri günün uygulama süresi de bugüne taşınır.
func TestAlignCarriesApps(t *testing.T) {
	r := newRig(t)
	r.saveApp2(game, 60)
	r.front(game)
	r.run(10 * time.Minute)
	r.wall = r.wall.Add(24 * time.Hour)
	r.tick(context.Background())
	r.run(5 * time.Minute)
	r.wall = r.wall.Add(-24 * time.Hour)
	r.tick(context.Background())
	if err := r.Align(kid); err != nil {
		t.Fatal(err)
	}
	if st := r.of(kid); st.Rules[0].Remaining > 45*time.Minute || st.Apps[0].Used < 15*time.Minute {
		t.Fatalf("%+v", st)
	}
}

// 5.0 veritabanı açılır, kuralı bilgisayar sınırı olarak kalır.
func TestMigrateFrom50(t *testing.T) {
	r := newRig(t)
	d := openOld(t, filepath.Join(t.TempDir(), "eski.db"))
	r.db = d
	r.open()
	st := r.of(kid)
	if len(st.Rules) != 1 || !st.Rules[0].whole() || st.Rules[0].Minutes != 60 {
		t.Fatalf("%+v", st.Rules)
	}
	r.saveApp2(game, 5)
	if st = r.of(kid); len(st.Rules) != 2 {
		t.Fatalf("%+v", st.Rules)
	}
}

func openOld(t *testing.T, path string) *db.DB {
	t.Helper()
	d, err := db.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	if err := d.Migrate("balance", schema[:1]...); err != nil {
		t.Fatal(err)
	}
	if _, err := d.Exec(`INSERT INTO balance_accounts VALUES (?, 'PC\cocuk', 'TR', '2027-01-10');
		INSERT INTO balance_rules (sid, app, minutes, action) VALUES (?, '', 60, 'lock')`, kid, kid); err != nil {
		t.Fatal(err)
	}
	return d
}
