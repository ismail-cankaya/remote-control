package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

const allDays = Days(1<<7 - 1)

func at(day, hour, min int) time.Time { return time.Date(2027, 1, day, hour, min, 0, 0, time.UTC) }

func days(n ...int) Days { d, _ := DaysOf(n); return d }

// 2027-01-10 pazardır.
func TestEvaluateHours(t *testing.T) {
	day := []Window{{allDays, 9 * 60, 21 * 60}}
	night := []Window{{days(5), 22 * 60, 2 * 60}} // cuma 22:00 – cumartesi 02:00
	split := []Window{{allDays, 9 * 60, 12 * 60}, {allDays, 13 * 60, 17 * 60}}
	touch := []Window{{allDays, 9 * 60, 12 * 60}, {allDays, 12 * 60, 15 * 60}}
	late := []Window{{allDays, 20 * 60, 0}, {allDays, 0, 60}} // 20:00 – ertesi gün 01:00, iki dilim
	mon := []Window{{days(1), 9 * 60, 17 * 60}}
	var none time.Time
	for _, c := range []struct {
		name  string
		hours []Window
		now   time.Time
		extra time.Time
		over  bool
		until time.Time // sıfır: bitiş yok
	}{
		{"açık", day, at(10, 20, 30), none, false, at(10, 21, 0)},
		{"tam başlangıç", day, at(10, 9, 0), none, false, at(10, 21, 0)},
		{"tam bitiş", day, at(10, 21, 0), none, true, at(11, 9, 0)},
		{"sabah erken", day, at(10, 6, 0), none, true, at(10, 9, 0)},
		{"gece dilimi, ilk gün", night, at(15, 23, 0), none, false, at(22, 0, 0)}, // cumartesi seçilmemiş: cumaya dek serbest
		{"seçilen gün, dilimden önce", night, at(15, 21, 0), none, true, at(15, 22, 0)},
		{"iki dilim arası", split, at(10, 12, 30), none, true, at(10, 13, 0)},
		{"bitişik dilimler birleşir", touch, at(10, 10, 0), none, false, at(10, 15, 0)},
		{"gece yarısında birleşen dilimler", late, at(10, 23, 0), none, false, at(11, 1, 0)},
		{"seçilmemiş gün serbest", mon, at(12, 3, 0), none, false, at(18, 0, 0)},
		{"seçilmemiş günün sonu", mon, at(10, 23, 55), none, false, at(11, 0, 0)},
		{"seçilen günde dilim bitti", mon, at(11, 18, 0), none, true, at(12, 0, 0)},
		{"ek süre açık tutar", day, at(10, 21, 10), at(10, 21, 30), false, at(10, 21, 30)},
		{"ek süre bitti", day, at(10, 21, 30), at(10, 21, 30), true, at(11, 9, 0)},
		{"ek süre dilime eklenir", day, at(10, 20, 50), at(10, 21, 30), false, at(10, 21, 30)},
		{"ek süre sonraki dilime uzanır", split, at(10, 12, 30), at(10, 13, 30), false, at(10, 17, 0)},
	} {
		v := EvaluateHours(Rule{Hours: c.hours}, "x", c.now, c.extra)
		if v.Over != c.over || !v.Until.Equal(c.until) || !c.over && v.Remaining != c.until.Sub(c.now) {
			t.Errorf("%s: %+v, beklenen %v %v", c.name, v, c.over, c.until)
		}
	}
	// Gece dilimi ertesi gün de seçiliyse 02:00'de biter.
	two := []Window{{days(5, 6), 22 * 60, 2 * 60}}
	if v := EvaluateHours(Rule{Hours: two}, "x", at(16, 1, 0), none); v.Over || !v.Until.Equal(at(16, 2, 0)) {
		t.Errorf("gece yarısından sonra %+v", v)
	}
	if v := EvaluateHours(Rule{Hours: two}, "x", at(16, 3, 0), none); !v.Over || !v.Until.Equal(at(16, 22, 0)) {
		t.Errorf("gece dilimi bitti %+v", v)
	}
	// Bütün gün serbest olan iki dilimin sonu yoktur.
	full := []Window{{allDays, 0, 12 * 60}, {allDays, 12 * 60, 0}}
	if v := EvaluateHours(Rule{Hours: full}, "x", at(10, 5, 0), none); !v.Endless || v.Over {
		t.Errorf("sonsuz %+v", v)
	}
}

// Her kural birleşiminin sonucu. Tablo docs/adr/0068-digital-balance.md ile aynıdır; "eylem"
// motorun yaptığı, "neden" ekranda yazandır.
func TestRulePriority(t *testing.T) {
	const (
		none, open, closed, free     = "yok", "açık", "kapalı", "seçilmemiş gün"
		left, over, dayOff, skipTday = "kaldı", "doldu", "uygulanmayan gün", "bugün uygulama"
	)
	type row struct {
		exempt       bool
		hours, limit string // hours eylemi karartma, limit eylemi kilit
		app          string // uygulama sınırı; eylemi karartma
		reason       string
		isOver       bool
		act          string // "", dim, lock
	}
	rows := []row{
		{false, none, none, none, NowNone, false, ""},
		{false, none, left, none, NowLimit, false, ""},
		{false, none, over, none, NowLimit, true, "lock"},
		{false, none, dayOff, none, NowDayOff, false, ""},
		{false, none, skipTday, none, NowSkipped, false, ""},

		{false, open, none, none, NowHours, false, ""},
		{false, open, left, none, NowLimit, false, ""}, // önce günlük sınır dolacak
		{false, open, over, none, NowLimit, true, "lock"},
		{false, open, dayOff, none, NowHours, false, ""},
		{false, open, skipTday, none, NowHours, false, ""},

		{false, closed, none, none, NowHours, true, "dim"},
		{false, closed, left, none, NowHours, true, "dim"},
		{false, closed, over, none, NowLimit, true, "lock"}, // ikisi de doldu: ağır olan
		{false, closed, dayOff, none, NowHours, true, "dim"},
		{false, closed, skipTday, none, NowHours, true, "dim"},

		{false, free, none, none, NowDayOff, false, ""},
		{false, free, left, none, NowLimit, false, ""},
		{false, free, over, none, NowLimit, true, "lock"},
		{false, free, dayOff, none, NowDayOff, false, ""},
		{false, free, skipTday, none, NowSkipped, false, ""},

		{false, skipTday, none, none, NowSkipped, false, ""},
		{false, skipTday, left, none, NowLimit, false, ""},
		{false, skipTday, over, none, NowLimit, true, "lock"},
		{false, skipTday, dayOff, none, NowSkipped, false, ""},
		{false, skipTday, skipTday, none, NowSkipped, false, ""},

		{false, none, none, left, "app", false, ""},
		{false, none, none, over, "app", true, "dim"},
		{false, none, left, over, "app", true, "dim"},
		{false, none, over, over, NowLimit, true, "lock"},
		{false, open, left, over, "app", true, "dim"},
		{false, closed, left, over, NowHours, true, "dim"}, // eylemler eşit: saat önde
		{false, closed, over, over, NowLimit, true, "lock"},
		{false, none, dayOff, over, "app", true, "dim"},
		{false, free, skipTday, left, "app", false, ""},

		{true, none, none, none, NowExempt, false, ""},
		{true, none, over, none, NowExempt, false, ""},
		{true, closed, none, none, NowExempt, false, ""},
		{true, closed, over, none, NowExempt, false, ""},
		{true, none, none, over, NowExempt, false, ""},
		{true, closed, over, over, NowExempt, false, ""},
	}
	for _, c := range rows {
		t.Run(c.hours+"/"+c.limit+"/"+c.app+map[bool]string{true: "/istisna"}[c.exempt], func(t *testing.T) {
			r := newRig(t) // pazar 12:00 (TR)
			r.front(game)
			r.run(10 * time.Minute)
			must := func(err error) {
				t.Helper()
				if err != nil {
					t.Fatal(err)
				}
			}
			skip := func(state string, hours bool) {
				if state != skipTday {
					return
				}
				st := r.of(kid)
				id := int64(0)
				if hours {
					id = st.Hours.ID
				} else {
					for _, x := range st.Rules {
						if x.whole() {
							id = x.ID
						}
					}
				}
				must(r.Skip(kid, id, true))
			}
			if c.exempt {
				must(r.SetExempt(context.Background(), kid, game.Keys[0], true))
			}
			if c.hours != none {
				w := map[string]Window{open: {allDays, 9 * 60, 21 * 60}, closed: {allDays, 18 * 60, 21 * 60},
					skipTday: {allDays, 18 * 60, 21 * 60}, free: {days(3), 18 * 60, 21 * 60}}[c.hours]
				must(r.SaveHours(kid, []Window{w}, ActionDim))
				skip(c.hours, true)
			}
			if c.limit != none {
				m := map[string]int{left: 60, over: 5, dayOff: 5, skipTday: 5}[c.limit]
				off := Days(0)
				if c.limit == dayOff {
					off = days(7)
				}
				must(r.SaveLimit(context.Background(), kid, "", m, ActionLock, LimitDays{Off: &off}))
				skip(c.limit, false)
			}
			if c.app != none {
				r.saveApp2(game, map[string]int{left: 40, over: 5}[c.app])
				must(r.Save(context.Background(), kid, game.Keys[0], map[string]int{left: 40, over: 5}[c.app], ActionDim))
			}
			r.tick(context.Background())
			now := r.of(kid).Now
			reason := now.Reason
			if reason == NowLimit && now.App != "" {
				reason = "app"
			}
			if reason != c.reason || now.Over != c.isOver {
				t.Errorf("ekranda %s %v, beklenen %s %v", reason, now.Over, c.reason, c.isOver)
			}
			r.run(70 * time.Second)
			act := ""
			switch {
			case r.locks > 0:
				act = "lock"
			case r.shade != nil:
				act = "dim"
				// Karartmada yazan kural ekrandaki kuraldır.
				if r.shade.rule != now.Rule {
					t.Errorf("karartma %d, ekrandaki %d", r.shade.rule, now.Rule)
				}
			}
			if act != c.act {
				t.Errorf("eylem %q, beklenen %q", act, c.act)
			}
		})
	}
}

func (r *rig) hours(action string, w ...Window) int64 {
	r.t.Helper()
	if err := r.SaveHours(kid, w, action); err != nil {
		r.t.Fatal(err)
	}
	return r.of(kid).Hours.ID
}

// Dilim biterken uyarı, kilit ve yeniden açılma; sayaç etkilenmez.
func TestHoursFlow(t *testing.T) {
	r := newRig(t) // 12:00
	r.hours(ActionLock, Window{allDays, 9 * 60, 12*60 + 30}, Window{allDays, 14 * 60, 15 * 60})
	r.run(21 * time.Minute)
	if len(r.notices) != 1 || r.notices[0].Kind != NoticeSoon || !r.notices[0].Hours {
		t.Fatalf("uyarı %+v", r.notices)
	}
	r.run(9*time.Minute + 5*time.Second)
	if r.locks != 1 || r.count(EventReached) != 1 || !r.events[0].Hours {
		t.Fatalf("kilit %d, olaylar %+v", r.locks, r.events)
	}
	r.setLocked(1, false)
	r.run(50 * time.Second)
	if r.locks != 1 {
		t.Fatal("kilit açılınca süre verilmedi")
	}
	r.run(20 * time.Second)
	if r.locks != 2 || r.count(EventReached) != 1 {
		t.Fatalf("kilit %d, olaylar %+v", r.locks, r.events)
	}
	r.run(2 * time.Hour) // 14:30, kilitliydi
	r.setLocked(1, false)
	r.run(2 * time.Minute)
	if r.locks != 2 || r.of(kid).Now.Over {
		t.Fatal("ikinci dilimde kullanım serbest değil")
	}
	r.run(29 * time.Minute)
	if r.locks != 3 || r.count(EventReached) != 2 {
		t.Fatalf("ikinci dilimin sonu: kilit %d, olay %d", r.locks, r.count(EventReached))
	}
}

// Dilim biterken verilen ek süre bir kez eklenir; sonraki gün dilim değişmemiştir.
func TestHoursExtraTime(t *testing.T) {
	r := newRig(t)
	id := r.hours(ActionLock, Window{allDays, 9 * 60, 12*60 + 5})
	grant := func(m int) error {
		t.Helper()
		q := r.of(kid).Hours.Ask
		if q == nil {
			t.Fatal("istek yok")
		}
		return r.Answer(kid, id, q.ID, m)
	}
	if err := r.Ask("", id); err != nil {
		t.Fatal(err)
	}
	if err := grant(15); err != nil {
		t.Fatal(err)
	}
	h := r.of(kid).Hours
	if h.Remaining != 20*time.Minute || h.Extra != 15*time.Minute {
		t.Fatalf("bitmeden verilen süre %v (ek %v)", h.Remaining, h.Extra)
	}
	if err := grant(15); !errors.Is(err, ErrAnswered) {
		t.Fatalf("ikinci yanıt %v", err)
	}
	// Servis yeniden başlayınca durur.
	r.open()
	r.tick(context.Background())
	if h = r.of(kid).Hours; h.Remaining != 20*time.Minute || len(h.Hours) != 1 {
		t.Fatalf("yeniden başlayınca %+v", h)
	}
	r.run(21 * time.Minute)
	if r.locks != 1 {
		t.Fatalf("ek süre bitince kilit %d", r.locks)
	}
	// Bittikten sonra verilen süre yanıt anından başlar.
	r.setLocked(1, false)
	r.run(10 * time.Second)
	if err := r.Ask("", id); err != nil {
		t.Fatal(err)
	}
	r.run(20 * time.Second)
	if err := grant(30); err != nil {
		t.Fatal(err)
	}
	if h = r.of(kid).Hours; h.Over || h.Remaining != 30*time.Minute {
		t.Fatalf("bittikten sonra %+v", h.Verdict)
	}
	// Ertesi gün dilim eski hâlindedir.
	r.setLocked(1, true)
	r.wall, r.up, r.awake = r.wall.Add(24*time.Hour), r.up+24*time.Hour, r.awake+24*time.Hour
	r.tick(context.Background())
	if h = r.of(kid).Hours; !h.Over || h.Extra != 0 {
		t.Fatalf("ertesi gün %+v", h)
	}
}

// Ek süre, eklendiği günün sonunu aşmaz; gece yarısında biten dilim ertesi güne uzayabilir.
func TestHoursExtraEndsWithDay(t *testing.T) {
	for _, c := range []struct {
		name string
		to   int
		want time.Duration
	}{
		{"23:00'te bitti, saat 23:50", 23 * 60, 10 * time.Minute},
		{"gece yarısında bitecek", 0, 40 * time.Minute},
	} {
		r := newRig(t)
		r.wall = time.Date(2027, 1, 10, 20, 50, 0, 0, time.UTC) // 23:50
		id := r.hours(ActionLock, Window{allDays, 9 * 60, c.to})
		if err := r.Ask("", id); err != nil {
			t.Fatal(err)
		}
		if err := r.Answer(kid, id, r.of(kid).Hours.Ask.ID, 30); err != nil {
			t.Fatal(err)
		}
		if got := r.of(kid).Hours.Remaining; got != c.want {
			t.Errorf("%s: %v kaldı, beklenen %v", c.name, got, c.want)
		}
	}
}

// Saat dilimini değiştirmek kullanım saatini kaydırmaz.
func TestHoursIgnoreZoneChange(t *testing.T) {
	r := newRig(t) // 12:00 TR
	r.hours(ActionLock, Window{allDays, 18 * 60, 21 * 60})
	r.zone = "NZ" // bilgisayarda 22:00; UTC olsa 09:00
	r.tick(context.Background())
	if h := r.of(kid).Hours; !h.Over || !h.Until.Equal(at(10, 18, 0)) {
		t.Fatalf("dilim değişince %+v", h.Verdict)
	}
	if err := r.Align(kid); err != nil {
		t.Fatal(err)
	}
	if h := r.of(kid).Hours; !h.Over || !h.Until.Equal(at(11, 18, 0)) {
		t.Fatalf("düzeltilince %+v", h.Verdict)
	}
}

// İstisna süreyi durdurur, uygulamanın kendi kullanımı yazılır; yardımcı kapanınca istisna biter.
func TestExemptApp(t *testing.T) {
	r := newRig(t)
	r.limit(30, ActionLock)
	if err := r.SetExempt(context.Background(), kid, game.Keys[0], true); !errors.Is(err, ErrNoApp) {
		t.Fatalf("bilinmeyen uygulama %v", err)
	}
	r.front(game)
	r.run(10 * time.Minute)
	if err := r.SetExempt(context.Background(), kid, game.Keys[0], true); err != nil {
		t.Fatal(err)
	}
	r.run(time.Hour)
	st := r.of(kid)
	if st.Used != 10*time.Minute || r.locks != 0 || len(st.Exempt) != 1 || st.Now.Reason != NowExempt || st.Now.App != game.Name {
		t.Fatalf("istisna: %v, kilit %d, %+v", st.Used, r.locks, st.Now)
	}
	if len(st.Apps) != 1 || st.Apps[0].Used != 70*time.Minute {
		t.Errorf("uygulamanın kendi süresi %+v", st.Apps)
	}
	// Yeniden başlayınca durur, süre de kaybolmaz.
	r.open()
	r.tick(context.Background())
	r.run(5 * time.Minute)
	r.used(kid, 10*time.Minute)
	// Yardımcısı kapatılan hesapta son uygulama istisna sayılmaz.
	r.helper = false
	r.run(5 * time.Minute)
	r.used(kid, 15*time.Minute)
	r.raw = func() (*App, bool) { return &game, true }
	r.run(5 * time.Minute)
	r.used(kid, 20*time.Minute)
	r.helper = true
	r.tick(context.Background())
	if err := r.SetExempt(context.Background(), kid, game.Keys[0], false); err != nil {
		t.Fatal(err)
	}
	if n := r.of(kid).Now; n.Reason == NowExempt && n.App != game.Name {
		t.Errorf("istisna silinince %+v", n)
	}
	r.run(5 * time.Minute)
	r.used(kid, 25*time.Minute)
}

// Tarayıcıdan kurulan uygulamanın istisnası tarayıcıyı kapsamaz; yalnız dosya adıyla tanınan
// uygulama istisna olamaz.
func TestExemptIsStrict(t *testing.T) {
	r := newRig(t)
	pwa := App{Keys: []string{"start:ders", browser.Keys[1]}, Name: "Ders"}
	r.listed = map[string]App{"start:ders": pwa, "start:oyun": {Keys: []string{"exe:oyun.exe"}, Name: "Oyun"}}
	if err := r.SetExempt(context.Background(), kid, "start:ders", true); err != nil {
		t.Fatal(err)
	}
	r.front(pwa)
	r.run(5 * time.Minute)
	r.used(kid, 0)
	r.front(browser)
	r.run(5 * time.Minute)
	r.used(kid, 5*time.Minute)
	if err := r.SetExempt(context.Background(), kid, "start:oyun", true); !errors.Is(err, ErrWeakApp) {
		t.Fatalf("dosya adı %v", err)
	}
	// Aynı uygulama iki kez eklenmez.
	if err := r.SetExempt(context.Background(), kid, "start:ders", true); err != nil || len(r.of(kid).Exempt) != 1 {
		t.Fatalf("yineleme %v", err)
	}
}

// İstisna uygulamaya geçip dönmek uyarı süresini baştan başlatmaz.
func TestExemptDoesNotResetGrace(t *testing.T) {
	r := newRig(t)
	r.limit(1, ActionLock)
	r.front(game)
	r.run(30 * time.Second)
	if err := r.SetExempt(context.Background(), kid, game.Keys[0], true); err != nil {
		t.Fatal(err)
	}
	r.run(time.Minute)
	if r.locks != 0 {
		t.Fatal("istisna öndeyken kilitlendi")
	}
	r.act.App = nil
	r.run(35 * time.Second)
	if r.locks != 1 {
		t.Fatalf("kilit %d", r.locks)
	}
}

func TestSaveHoursAndDays(t *testing.T) {
	r := newRig(t)
	for _, w := range [][]Window{nil, {{0, 60, 120}}, {{allDays, 60, 60}}, {{allDays, -1, 60}}, {{allDays, 60, dayMinutes}}, make([]Window, maxWindows+1)} {
		if err := r.SaveHours(kid, w, ActionLock); err == nil {
			t.Errorf("%v kabul edildi", w)
		}
	}
	if err := r.SaveHours(parent, []Window{{allDays, 60, 120}}, ActionLock); !errors.Is(err, ErrNoOtherAdmin) {
		t.Errorf("tek yönetici %v", err)
	}
	id := r.hours(ActionWarn, Window{allDays, 60, 120})
	if !r.Limited(kid) || !r.AnyLimits() {
		t.Error("kullanım saati Yönetici Modu korumasını başlatmadı")
	}
	limit := r.limit(60, ActionLock) // ayrı kuraldır
	off := days(6, 7)
	if err := r.SaveLimit(context.Background(), kid, "", 90, ActionLock, LimitDays{Off: &off}); err != nil {
		t.Fatal(err)
	}
	r.limit(120, ActionLock) // eski uygulama günleri bilmez: korunur
	if again := r.hours(ActionLock, Window{days(1), 60, 120}); again != id {
		t.Errorf("ikinci kullanım saati kuralı açıldı: %d %d", id, again)
	}
	r.open()
	r.tick(context.Background())
	st := r.of(kid)
	if len(st.Rules) != 1 || st.Rules[0].ID != limit || st.Rules[0].OffDays != off || !st.Rules[0].Off ||
		st.Hours == nil || st.Hours.Action != ActionLock || st.Hours.Hours[0].Days != days(1) {
		t.Fatalf("%+v %+v", st.Rules, st.Hours)
	}
	if err := r.Remove(kid, id); err != nil || r.of(kid).Hours != nil {
		t.Fatalf("kaldırılmadı: %v", err)
	}
}

func TestDaysAndOpenText(t *testing.T) {
	if _, ok := DaysOf([]int{0}); ok {
		t.Error("0. gün kabul edildi")
	}
	if l := days(1, 7).List(); len(l) != 2 || l[0] != 1 || l[1] != 7 || !days(7).has(at(10, 1, 0)) || days(1).has(at(10, 1, 0)) {
		t.Errorf("günler %v", l)
	}
	for want, x := range map[string]time.Time{"21:00": at(10, 21, 0), "yarın 09:00": at(11, 9, 0), "çarşamba 09:05": at(13, 9, 5)} {
		if got := openText(at(10, 20, 0), x); got != want {
			t.Errorf("%q, beklenen %q", got, want)
		}
	}
}
