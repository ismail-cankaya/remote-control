package balance

import (
	"context"
	"errors"
	"path/filepath"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

const (
	kid    = "S-1-5-21-1-1001"
	parent = "S-1-5-21-1-1002"
)

// rig sahte bilgisayardır: duvar saati, uyku ve oturumlar elle ilerler.
type rig struct {
	*Engine
	t         *testing.T
	db        *db.DB
	wall      time.Time
	up, awake time.Duration
	zone      string
	sessions  []Session
	act       Activity
	helper    bool // yardımcı yanıt veriyor
	listed    map[string]App
	lockWorks bool
	notices   []Notice
	locks     int
	shade     *Shade
	shadeErr  error
	shadeAsk  bool
	sleeps    int
	sleepErr  error
	raw       func() (*App, bool) // SYSTEM sürecinin gördüğü
	left      int                 // ekrandan ayrılan oturum
	eventMu   sync.Mutex
	events    []Event
}

var offsets = map[string]int{"TR": 3 * 3600, "UTC": 0, "NZ": 13 * 3600}

func (r *rig) open() {
	r.t.Helper()
	var err error
	r.Engine, err = Open(Options{
		DB:       r.db,
		Sessions: func() ([]Session, error) { return append([]Session{}, r.sessions...), nil },
		Activity: func(context.Context, uint32) (Activity, bool) { return r.act, r.helper },
		Resolve: func(_ context.Context, id string) (App, error) {
			if a, ok := r.listed[id]; ok && r.helper {
				return a, nil
			}
			return App{}, errors.New("yok")
		},
		Installed: func(context.Context) ([]App, error) {
			var out []App
			for _, a := range r.listed {
				out = append(out, a)
			}
			return out, nil
		},
		Notify: func(_ context.Context, _ uint32, n Notice) error {
			if !r.helper {
				return errors.New("yok")
			}
			r.notices = append(r.notices, n)
			return nil
		},
		Lock: func(_ context.Context, id uint32) error {
			if !r.helper {
				return errors.New("yok")
			}
			if r.lockWorks {
				r.locks++
				r.setLocked(id, true)
			}
			return nil
		},
		Front: func(context.Context, uint32) (*App, bool, bool) {
			if r.raw == nil {
				return nil, false, false
			}
			a, ok := r.raw()
			return a, false, ok
		},
		Shade: func(_ context.Context, _ uint32, v *Shade) (bool, error) {
			if v == nil || r.shadeErr == nil {
				r.shade = v
			}
			asked := r.shadeAsk && v != nil
			r.shadeAsk = r.shadeAsk && v == nil
			return asked, r.shadeErr
		},
		Sleep: func() error {
			if r.sleepErr == nil {
				r.sleeps++
			}
			return r.sleepErr
		},
		Disconnect: func(id uint32) error {
			r.left++
			for i, s := range r.sessions {
				if s.ID == id {
					r.sessions = append(r.sessions[:i], r.sessions[i+1:]...)
					break
				}
			}
			return nil
		},
		Accounts: func() ([]Account, error) {
			return []Account{{SID: kid, Name: `PC\cocuk`}, {SID: parent, Name: `PC\anne`, Admin: true}}, nil
		},
		Zone:     func() string { return r.zone },
		Offset:   func(z string, _ time.Time) (int, bool) { o, ok := offsets[z]; return o, ok },
		Now:      func() time.Time { return r.wall },
		Uptime:   func() time.Duration { return r.up },
		Awake:    func() time.Duration { return r.awake },
		LockWait: time.Millisecond,
		Event: func(x Event) {
			r.eventMu.Lock()
			defer r.eventMu.Unlock()
			r.events = append(r.events, x)
		},
	})
	if err != nil {
		r.t.Fatal(err)
	}
}

func newRig(t *testing.T) *rig {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	r := &rig{t: t, db: d, wall: time.Date(2027, 1, 10, 9, 0, 0, 0, time.UTC), up: time.Hour, awake: time.Hour,
		zone: "TR", sessions: []Session{{ID: 1, SID: kid, Name: `PC\cocuk`}}, helper: true, lockWorks: true}
	r.open()
	r.tick(context.Background())
	return r
}

func (r *rig) setLocked(id uint32, v bool) {
	for i := range r.sessions {
		if r.sessions[i].ID == id {
			r.sessions[i].Locked = v
		}
	}
}

// run bilgisayarı açık ve uyanık d kadar ilerletir.
func (r *rig) run(d time.Duration) {
	for ; d > 0; d -= tickEvery {
		r.wall, r.up, r.awake = r.wall.Add(tickEvery), r.up+tickEvery, r.awake+tickEvery
		r.tick(context.Background())
	}
}

func (r *rig) of(sid string) AccountState {
	r.t.Helper()
	list, err := r.State()
	if err != nil {
		r.t.Fatal(err)
	}
	for _, a := range list {
		if a.SID == sid {
			return a
		}
	}
	r.t.Fatalf("hesap yok: %s", sid)
	return AccountState{}
}

func (r *rig) used(sid string, want time.Duration) {
	r.t.Helper()
	if got := r.of(sid).Used; (got - want).Abs() > 2*tickEvery {
		r.t.Fatalf("kullanım %v, beklenen %v", got, want)
	}
}

func (r *rig) limit(minutes int, action string) int64 {
	r.t.Helper()
	if err := r.Save(context.Background(), kid, "", minutes, action); err != nil {
		r.t.Fatal(err)
	}
	return r.of(kid).Rules[0].ID
}

func TestEvaluate(t *testing.T) {
	for _, c := range []struct {
		name string
		skip string
		used time.Duration
		want Verdict
	}{
		{"kullanılmadı", "", 0, Verdict{Remaining: time.Hour}},
		{"kaldı", "", 59 * time.Minute, Verdict{Remaining: time.Minute}},
		{"tam doldu", "", time.Hour, Verdict{Over: true}},
		{"aşıldı", "", 2 * time.Hour, Verdict{Over: true}},
		{"bugün uygulanmıyor", "2027-01-10", 2 * time.Hour, Verdict{Skipped: true}},
		{"dün uygulanmamıştı", "2027-01-09", 2 * time.Hour, Verdict{Over: true}},
	} {
		c.want.Today = 60
		if got := Evaluate(Rule{Minutes: 60, Action: ActionLock, SkipDay: c.skip}, "2027-01-10", c.used); got != c.want {
			t.Errorf("%s: %+v", c.name, got)
		}
	}
}

func TestCountsOnlyUse(t *testing.T) {
	r := newRig(t)
	r.run(10 * time.Minute)
	r.used(kid, 10*time.Minute)
	r.setLocked(1, true)
	r.run(10 * time.Minute)
	r.used(kid, 10*time.Minute) // kilitli
	r.setLocked(1, false)
	r.act.Idle = 6 * time.Minute
	r.run(10 * time.Minute)
	r.used(kid, 10*time.Minute) // dokunulmuyor
	r.act.Sound = true
	r.run(10 * time.Minute)
	r.used(kid, 20*time.Minute) // film izleniyor
	r.act.Sound = false
	r.run(10 * time.Minute)
	r.used(kid, 21*time.Minute) // sessizlik en çok soundHold sayılır
}

func TestHelperGoneStillCounts(t *testing.T) {
	r := newRig(t)
	r.act.Idle, r.helper = time.Hour, false
	r.run(10 * time.Minute)
	r.used(kid, 10*time.Minute)
}

func TestSleepNotCounted(t *testing.T) {
	r := newRig(t)
	r.run(5 * time.Minute)
	r.wall, r.up = r.wall.Add(3*time.Hour), r.up+3*time.Hour // uyku: Awake durur
	r.run(5 * time.Minute)
	r.used(kid, 10*time.Minute)
	if len(r.events) != 0 {
		t.Fatalf("uyku saat değişikliği sayıldı: %+v", r.events)
	}
	// Awake'in uykuyu saydığı bilgisayarda da uzun ara sayılmaz.
	r.wall, r.up, r.awake = r.wall.Add(time.Hour), r.up+time.Hour, r.awake+time.Hour
	r.run(5 * time.Minute)
	r.used(kid, 15*time.Minute)
}

func TestRestartKeepsUse(t *testing.T) {
	r := newRig(t)
	id := r.limit(60, ActionLock)
	r.run(30 * time.Minute)
	r.open() // hizmet kapanırken yazamadı: en çok flushEvery kaybolur
	r.tick(context.Background())
	if got := r.of(kid); got.Used < 30*time.Minute-flushEvery-tickEvery || len(got.Rules) != 1 || got.Rules[0].ID != id {
		t.Fatalf("yeniden başlayınca %+v", got)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	r.run(time.Minute)
	before := r.of(kid).Used
	r.Run(ctx) // düzgün kapanış her şeyi yazar
	r.open()
	if got := r.of(kid).Used; got != before {
		t.Fatalf("kapanışta yazılan %v, beklenen %v", got, before)
	}
}

func TestLockFlow(t *testing.T) {
	r := newRig(t)
	r.limit(20, ActionLock)
	r.run(11 * time.Minute)
	if len(r.notices) != 1 || r.notices[0].Kind != NoticeSoon || r.notices[0].Left > 10*time.Minute {
		t.Fatalf("10 dakika uyarısı: %+v", r.notices)
	}
	r.run(8*time.Minute + 10*time.Second)
	if len(r.notices) != 2 || r.notices[1].Left > time.Minute || r.locks != 0 {
		t.Fatalf("1 dakika uyarısı: %+v, kilit %d", r.notices, r.locks)
	}
	r.run(70 * time.Second)
	if r.locks != 1 || r.left != 0 {
		t.Fatalf("süre dolunca kilit %d, ayrılma %d", r.locks, r.left)
	}
	if len(r.events) != 1 || r.events[0].Kind != EventReached {
		t.Fatalf("olaylar %+v", r.events)
	}
	// Kilit açılınca uyarı hemen, kilit 60 sn sonra.
	r.notices = nil
	r.setLocked(1, false)
	r.run(50 * time.Second)
	if len(r.notices) != 1 || r.notices[0].Kind != NoticeOver || r.notices[0].In != Grace || r.locks != 1 {
		t.Fatalf("açılınca: %+v, kilit %d", r.notices, r.locks)
	}
	r.run(20 * time.Second)
	if r.locks != 2 {
		t.Fatalf("60 sn sonra kilit %d", r.locks)
	}
	if len(r.events) != 1 {
		t.Fatalf("aynı gün yeniden yazıldı: %+v", r.events)
	}
}

func TestWakeGivesGrace(t *testing.T) {
	r := newRig(t)
	r.limit(1, ActionLock)
	r.run(90 * time.Second)
	r.setLocked(1, false)
	r.run(30 * time.Second)
	n := r.locks
	r.wall, r.up = r.wall.Add(time.Hour), r.up+time.Hour
	r.run(50 * time.Second)
	if r.locks != n {
		t.Fatal("uyanınca süre verilmeden kilitlendi")
	}
	r.run(20 * time.Second)
	if r.locks != n+1 {
		t.Fatal("uyandıktan 60 sn sonra kilitlenmedi")
	}
}

func TestLockWithoutHelper(t *testing.T) {
	for name, set := range map[string]func(*rig){
		"yardımcı kapalı": func(r *rig) { r.helper = false },
		"kilit gelmiyor":  func(r *rig) { r.lockWorks = false },
	} {
		t.Run(name, func(t *testing.T) {
			r := newRig(t)
			r.limit(1, ActionLock)
			set(r)
			r.run(3 * time.Minute)
			if r.left != 1 || len(r.sessions) != 0 {
				t.Fatalf("oturum ayrılmadı: %d", r.left)
			}
		})
	}
}

func TestWarnOnly(t *testing.T) {
	r := newRig(t)
	r.limit(1, ActionWarn)
	r.run(5 * time.Minute)
	if r.locks+r.left != 0 {
		t.Fatal("yalnız uyarı kilitledi")
	}
	if n := len(r.notices); n != 2 || r.notices[1].Kind != NoticeOver || r.notices[1].In != 0 {
		t.Fatalf("uyarılar %+v", r.notices)
	}
}

func TestMidnightAndSkip(t *testing.T) {
	r := newRig(t)
	r.wall = time.Date(2027, 1, 10, 20, 50, 0, 0, time.UTC) // TR 23.50
	r.open()
	r.tick(context.Background())
	id := r.limit(5, ActionLock)
	if err := r.Skip(kid, id, true); err != nil {
		t.Fatal(err)
	}
	r.run(9 * time.Minute)
	if a := r.of(kid); r.locks != 0 || !a.Rules[0].Skipped || a.Day != "2027-01-10" {
		t.Fatalf("bugün uygulanmamalıydı: %+v", a)
	}
	r.run(3 * time.Minute) // gece yarısı geçti
	a := r.of(kid)
	if a.Day != "2027-01-11" || a.Rules[0].Skipped || a.Used > 3*time.Minute {
		t.Fatalf("yeni gün: %+v", a)
	}
	r.run(5 * time.Minute)
	if r.locks == 0 {
		t.Fatal("ertesi gün kural dönmedi")
	}
}

func TestSkipOff(t *testing.T) {
	r := newRig(t)
	id := r.limit(1, ActionLock)
	_ = r.Skip(kid, id, true)
	r.run(3 * time.Minute)
	_ = r.Skip(kid, id, false)
	r.run(50 * time.Second)
	if r.locks != 0 {
		t.Fatal("uyarısız kilitlendi")
	}
	r.run(20 * time.Second)
	if r.locks != 1 {
		t.Fatal("kural geri gelmedi")
	}
	if err := r.Skip(kid, 999, true); !errors.Is(err, ErrUnknown) {
		t.Fatal(err)
	}
}

func TestClockAndZone(t *testing.T) {
	r := newRig(t)
	r.limit(60, ActionLock)
	r.run(30 * time.Minute)
	// Saat dilimi değişse de gün aynı kalır.
	r.zone = "NZ" // 09.30 UTC + 13 → 22.30, sonra ertesi gün
	r.wall = r.wall.Add(0)
	r.run(2 * time.Minute)
	r.used(kid, 32*time.Minute)
	// Saat iki gün geri alındı: gün değişmez, süre sürer.
	r.wall = r.wall.Add(-48 * time.Hour)
	r.run(time.Minute)
	a := r.of(kid)
	if a.Day != "2027-01-10" || !a.Ahead {
		t.Fatalf("geri alınınca %+v", a)
	}
	r.used(kid, 33*time.Minute)
	if len(r.events) != 1 || r.events[0].Jump > -47*time.Hour {
		t.Fatalf("saat olayı %+v", r.events)
	}
	// Yönetici günü düzeltir: süre kaybolmaz.
	if err := r.Align(kid); err != nil {
		t.Fatal(err)
	}
	a = r.of(kid)
	if a.Ahead || a.Day != "2027-01-08" || a.Zone != "NZ" {
		t.Fatalf("düzeltilince %+v", a)
	}
	r.used(kid, 33*time.Minute)
	// Gerçek gün gelince eski kayıt iki kez sayılmaz.
	r.wall = r.wall.Add(48 * time.Hour)
	r.run(time.Minute)
	r.used(kid, time.Minute)
	if len(r.events) != 2 || r.events[1].Jump < 47*time.Hour {
		t.Fatalf("ileri alma bildirilmedi %+v", r.events)
	}
}

func TestClockBackAcrossRestart(t *testing.T) {
	r := newRig(t)
	r.limit(60, ActionLock)
	r.run(30 * time.Minute)
	r.wall, r.up, r.awake = r.wall.Add(-24*time.Hour), time.Minute, time.Minute
	r.open()
	r.tick(context.Background())
	r.run(time.Minute)
	if a := r.of(kid); a.Day != "2027-01-10" || a.Used < 30*time.Minute {
		t.Fatalf("yeniden başlatıp saati geri almak: %+v", a)
	}
}

func TestTwoUsers(t *testing.T) {
	r := newRig(t)
	r.limit(10, ActionLock)
	r.run(5 * time.Minute)
	r.sessions = []Session{{ID: 2, SID: parent, Name: `PC\anne`}}
	r.run(20 * time.Minute)
	r.used(kid, 5*time.Minute)
	r.used(parent, 20*time.Minute)
	if r.locks != 0 {
		t.Fatal("başka hesap kilitlendi")
	}
	r.sessions = []Session{{ID: 1, SID: kid, Name: `PC\cocuk`}}
	r.run(7 * time.Minute)
	if r.locks == 0 {
		t.Fatal("dönünce sınır uygulanmadı")
	}
	if a := r.of(kid); !a.Current || r.of(parent).Current {
		t.Fatal("ekrandaki hesap yanlış")
	}
}

func TestSaveRules(t *testing.T) {
	r := newRig(t)
	for _, c := range []struct {
		sid     string
		minutes int
		action  string
		want    error
	}{
		{kid, 0, ActionLock, ErrInvalid}, {kid, 1441, ActionLock, ErrInvalid}, {kid, 10, "shutdown", ErrInvalid},
		{"S-1-5-yok", 10, ActionLock, ErrUnknown},
		{parent, 10, ActionLock, ErrNoOtherAdmin}, // tek yönetici kendini kilitleyemez
	} {
		if err := r.Save(context.Background(), c.sid, "", c.minutes, c.action); !errors.Is(err, c.want) {
			t.Errorf("%+v: %v", c, err)
		}
	}
	if r.AnyLimits() {
		t.Fatal("geçersiz sınır kaydedildi")
	}
	id := r.limit(10, ActionLock)
	if got := r.limit(30, ActionWarn); got != id || !r.Limited(kid) || r.Limited(parent) {
		t.Fatalf("değiştirilen sınır %d, ilk %d", got, id)
	}
	if err := r.Remove(kid, id); err != nil || r.AnyLimits() {
		t.Fatalf("kaldırma: %v", err)
	}
	r.open()
	if r.AnyLimits() {
		t.Fatal("kaldırılan sınır geri geldi")
	}
}
