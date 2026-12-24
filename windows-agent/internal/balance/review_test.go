package balance

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

var (
	craft = App{Keys: []string{"app:minecraft"}, Name: "Minecraft"}
)

// Kategori sınırı varken o kategorideki uygulamaya da sınır konur; biri ötekinin yerine geçmez.
func TestAppLimitBesideItsCategory(t *testing.T) {
	r := newRig(t)
	if err := r.Save(context.Background(), kid, "cat:game", 60, ActionDim); err != nil {
		t.Fatal(err)
	}
	r.see(craft)
	r.run(time.Minute)
	if err := r.Save(context.Background(), kid, craft.Keys[0], 30, ActionDim); err != nil {
		t.Fatal(err)
	}
	check := func(when string) {
		t.Helper()
		l := r.of(kid).Rules
		if len(l) != 2 || l[0].Category() != CategoryGame || l[0].Minutes != 60 || l[0].App.Name != "Oyunlar" || l[1].App.Name != "Minecraft" || l[1].Minutes != 30 {
			t.Fatalf("%s: %+v", when, l)
		}
	}
	check("kaydedince")
	r.open()
	check("yeniden açılınca")
	if err := r.Save(context.Background(), kid, "cat:game", 45, ActionDim); err != nil {
		t.Fatal(err)
	}
	if l := r.of(kid).Rules; len(l) != 2 || l[0].Minutes != 45 || l[1].Minutes != 30 {
		t.Errorf("kategori değişince %+v", l)
	}
}

// Uygulamanın sınırı başka adından konmuşsa süresi o ada yazılır; kategorisi yine sayılır.
func TestCategoryCountsAliasedApp(t *testing.T) {
	r := newRig(t)
	front := App{Keys: []string{"exe:javaw", "start:x1"}, Name: "Minecraft"}
	r.listed = map[string]App{"start:x1": {Keys: []string{"start:x1", "exe:javaw"}, Name: "Minecraft"}}
	for app, m := range map[string]int{"start:x1": 120, "cat:game": 60} {
		if err := r.Save(context.Background(), kid, app, m, ActionDim); err != nil {
			t.Fatal(err)
		}
	}
	if err := r.SetCategory(context.Background(), "start:x1", CategoryVideo); err != nil {
		t.Fatal(err)
	}
	if err := r.Save(context.Background(), kid, "cat:video", 60, ActionDim); err != nil {
		t.Fatal(err)
	}
	r.see(front)
	r.run(5 * time.Minute)
	for _, x := range r.of(kid).Rules {
		want := 5 * time.Minute
		if x.Category() == CategoryGame {
			want = 0
		}
		if x.Used < want || x.Used > want+time.Minute {
			t.Errorf("%s: %v sayıldı, beklenen %v", x.App.Name, x.Used, want)
		}
	}
}

// Listeden seçilen masaüstü uygulaması dosyasından tanınır; kategorisi yine geçer. Tarayıcıdan
// kurulan uygulama tarayıcının kategorisini almaz.
func TestCategoryFromList(t *testing.T) {
	r := newRig(t)
	browser := App{Keys: []string{"file:tarayici", "start:tarayici"}, Name: "Tarayıcı"}
	pwa := App{Keys: []string{"start:pwa", "file:tarayici", "start:tarayici"}, Name: "YouTube"}
	r.listed = map[string]App{"start:tarayici": {Keys: []string{"start:tarayici", "file:tarayici"}, Name: "Tarayıcı"}}
	if err := r.SetCategory(context.Background(), "start:tarayici", CategoryStudy); err != nil {
		t.Fatal(err)
	}
	for _, x := range []struct {
		app  App
		want string
	}{{browser, CategoryStudy}, {pwa, CategoryVideo}, {App{Keys: []string{"file:tarayici"}, Name: "tarayici"}, CategoryStudy}} {
		if got := r.categoryOf(x.app); got != x.want {
			t.Errorf("%v: %q, beklenen %q", x.app, got, x.want)
		}
	}
}

// Tahmin edilen kategori, süresi kuralın adına yazılan uygulamada da geçer.
func TestGuessedCategoryCountsAliasedApp(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{"start:x1": {Keys: []string{"start:x1", "exe:javaw"}, Name: "Minecraft"}}
	for app, m := range map[string]int{"start:x1": 120, "cat:game": 60} {
		if err := r.Save(context.Background(), kid, app, m, ActionDim); err != nil {
			t.Fatal(err)
		}
	}
	r.see(App{Keys: []string{"exe:javaw", "start:x1"}, Name: "Minecraft"})
	r.run(5 * time.Minute)
	for _, x := range r.of(kid).Rules {
		if x.Used < 5*time.Minute {
			t.Errorf("%s: %v sayıldı", x.App.Name, x.Used)
		}
	}
}

// Uyku da moladır: sabah açılan bilgisayar hemen molaya girmez.
func TestSleepIsABreak(t *testing.T) {
	r := newRig(t)
	if err := r.SetBreaks(kid, Breaks{Eyes: true, Every: 30, Length: 10, Force: true}); err != nil {
		t.Fatal(err)
	}
	r.run(28 * time.Minute)
	r.notices = nil
	r.wall, r.up = r.wall.Add(time.Hour), r.up+time.Hour // Awake ilerlemez
	r.run(5 * time.Minute)
	if len(r.notices) != 0 || r.shade != nil {
		t.Errorf("uykudan sonra %v %+v", r.told(), r.shade)
	}
	// Süren mola uykuda da ilerler.
	r.run(25*time.Minute + 2*tickEvery)
	if r.shade == nil {
		t.Fatal("mola gelmedi")
	}
	r.wall, r.up = r.wall.Add(10*time.Minute), r.up+10*time.Minute
	r.run(tickEvery)
	if r.shade != nil {
		t.Errorf("uykuda geçen mola bitmedi %+v", r.shade)
	}
}

// Yardımcıyı kapatmak uyarıyı engeller, molayı engellemez.
func TestBreakWithoutHelper(t *testing.T) {
	r := newRig(t)
	if err := r.SetBreaks(kid, Breaks{Every: 30, Length: 10, Force: true}); err != nil {
		t.Fatal(err)
	}
	r.run(10 * time.Minute)
	r.helper = false
	r.run(22 * time.Minute)
	if r.shade == nil || !r.shade.Break {
		t.Error("yardımcı kapalıyken mola gelmedi")
	}
}

// Ara verilmişken parola, arkada duran kapalı uygulamayı açmaz.
func TestPausePasswordKeepsAppClosed(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	r.set("aile1234")
	r.listed = map[string]App{craft.Keys[0]: craft}
	r.gateApp(craft.Keys[0], AppBlocked)
	r.see(craft)
	if r.shade == nil || !r.shade.Blocked {
		t.Fatalf("kapalı değil %+v", r.shade)
	}
	if err := r.Pause(kid, true); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	r.input(ShadeInput{Password: "aile1234"}, PadChoose)
	r.input(ShadeInput{Choice: ChoiceHalfHour}, PadDone)
	r.run(tickEvery)
	if r.shade == nil || !r.shade.Blocked {
		t.Errorf("kapalı uygulama açıldı %+v", r.shade)
	}
}

// Yalnız ödev saati olan hesabın da saat dilimi düzeltilebilir.
func TestAlignHomeworkZone(t *testing.T) {
	r := newRig(t)
	if err := r.SetHomework(kid, []Window{{Days: 127, From: 16 * 60, To: 18 * 60}}); err != nil {
		t.Fatal(err)
	}
	r.zone = "UTC"
	r.run(tickEvery)
	if z := r.of(kid).Zone; z != "TR" {
		t.Fatalf("dilim %q", z)
	}
	if err := r.Align(kid); err != nil {
		t.Fatal(err)
	}
	if z := r.of(kid).Zone; z != "UTC" {
		t.Errorf("dilim %q", z)
	}
}

// Özet okumak hesabın adını silmez.
func TestWeekKeepsName(t *testing.T) {
	r := newRig(t)
	if _, err := r.Week(parent, 0); err != nil {
		t.Fatal(err)
	}
	var name string
	if err := r.db.QueryRow(`SELECT COALESCE(MAX(name), '-') FROM balance_accounts WHERE sid = ?`, parent).Scan(&name); err != nil || name == "" {
		t.Errorf("ad %q %v", name, err)
	}
}

// 5.5.0'ın veritabanı kurallarıyla ve bugünkü süreyle açılır.
func TestUpgradeFrom55(t *testing.T) {
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	const v55 = 4
	if err := d.Migrate("balance", schema[:v55]...); err != nil {
		t.Fatal(err)
	}
	if _, err := d.Exec(`INSERT INTO balance_accounts (sid, name, zone, day) VALUES (?, 'PC\cocuk', 'TR', '2027-01-10');
		INSERT INTO balance_rules (sid, app, minutes, action) VALUES ('`+kid+`', '', 90, 'lock');
		INSERT INTO balance_rules (sid, app, minutes, action, hours) VALUES ('`+kid+`', '@hours', 0, 'dim', '[{"days":127,"from":540,"to":1260}]');
		INSERT INTO balance_usage (sid, day, app, ms) VALUES ('`+kid+`', '2027-01-10', '', 1800000)`, kid); err != nil {
		t.Fatal(err)
	}
	r := &rig{t: t, db: d, wall: time.Date(2027, 1, 10, 9, 0, 0, 0, time.UTC), up: time.Hour, awake: time.Hour, zone: "TR",
		sessions: []Session{{ID: 1, SID: kid, Name: `PC\cocuk`}}, helper: true, lockWorks: true}
	r.open()
	r.run(tickEvery)
	st := r.of(kid)
	if len(st.Rules) != 1 || st.Rules[0].Minutes != 90 || st.Rules[0].Action != ActionLock || st.Hours == nil || st.Used < 30*time.Minute || st.Gate != GateOpen || st.Shared || st.Breaks != (Breaks{}) {
		t.Errorf("%+v", st)
	}
}

// Ortak hesap kapatılınca ara da biter: tek hesaplı bilgisayarda kararan ekranı açacak parola kalmazdı.
func TestPauseEndsWithSharing(t *testing.T) {
	r := newRig(t)
	withPasswords(t, r, false)
	if err := r.Share("telefon", kid, true, `PC\anne`, winPassword); err != nil {
		t.Fatal(err)
	}
	if err := r.Pause(kid, true); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade == nil || r.shade.Password != PasswordWindows {
		t.Fatalf("ara %+v", r.shade)
	}
	if err := r.Share("telefon", kid, false, "", ""); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.shade != nil || r.of(kid).Paused {
		t.Errorf("ekran kararık kaldı %+v", r.shade)
	}
}

// Aynı hesabın iki oturumu da molada kararır; süre ve mola bir kez sayılır.
func TestBreakInBothSessions(t *testing.T) {
	r := newRig(t)
	seen := map[uint32]bool{}
	shade := r.o.Shade
	r.o.Shade = func(ctx context.Context, id uint32, v *Shade) (bool, error) {
		seen[id] = v != nil && v.Break
		return shade(ctx, id, v)
	}
	r.sessions = append(r.sessions, Session{ID: 2, SID: kid, Name: `PC\\cocuk`})
	if err := r.SetBreaks(kid, Breaks{Every: 15, Length: 5, Force: true}); err != nil {
		t.Fatal(err)
	}
	r.run(17 * time.Minute)
	if !seen[1] || !seen[2] {
		t.Errorf("kararan oturumlar %v", seen)
	}
	r.used(kid, 15*time.Minute)
}
