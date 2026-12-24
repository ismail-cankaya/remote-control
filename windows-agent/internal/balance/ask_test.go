package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

func (r *rig) rule() RuleState { r.t.Helper(); return r.of(kid).Rules[0] }

func (r *rig) count(kind string) (n int) {
	for _, x := range r.events {
		if x.Kind == kind {
			n++
		}
	}
	return n
}

func (r *rig) ask() *Ask {
	r.t.Helper()
	if err := r.Ask(kid, r.rule().ID); err != nil {
		r.t.Fatal(err)
	}
	return r.rule().Ask
}

func TestExtraTime(t *testing.T) {
	r := newRig(t)
	id := r.limit(30, ActionDim)
	r.run(31 * time.Minute)
	if r.shade == nil {
		t.Fatal("kararmadı")
	}
	r.shadeAsk = true // karartma ekranındaki düğme
	r.run(tickEvery)
	q := r.rule().Ask
	if q == nil || q.State != AskPending || r.count(EventAsk) != 1 {
		t.Fatalf("istek %+v", q)
	}
	r.run(tickEvery)
	if r.shade.Ask != AskPending {
		t.Fatalf("karartmada durum %q", r.shade.Ask)
	}
	// Art arda istek yenisini açmaz.
	if err := r.Ask(kid, id); err != nil || r.rule().Ask.ID != q.ID || r.count(EventAsk) != 1 {
		t.Fatal("ikinci istek açıldı", err)
	}
	for _, m := range []int{-15, 5, 45, 1440} {
		if err := r.Answer(kid, id, q.ID, m); !errors.Is(err, ErrInvalid) {
			t.Errorf("%d dakika: %v", m, err)
		}
	}
	r.notices = nil
	if err := r.Answer(kid, id, q.ID, 30); err != nil {
		t.Fatal(err)
	}
	if got := r.rule().Remaining; got != 30*time.Minute {
		t.Fatalf("kalan %v", got)
	}
	// İkinci yönetici: süre bir kez eklenir.
	if err := r.Answer(kid, id, q.ID, 60); !errors.Is(err, ErrAnswered) {
		t.Fatal(err)
	}
	if got := r.rule().Remaining; got != 30*time.Minute {
		t.Fatalf("iki kez eklendi: %v", got)
	}
	r.run(2 * tickEvery)
	if r.shade != nil || r.count(EventAskDone) != 1 {
		t.Fatal("karartma kalkmadı ya da istek kapanmadı")
	}
	if len(r.notices) != 1 || r.notices[0].Kind != NoticeGranted || r.notices[0].Left != 30*time.Minute {
		t.Fatalf("yanıt gösterilmedi: %+v", r.notices)
	}
	if err := r.Ask(kid, id); !errors.Is(err, ErrTooSoon) {
		t.Fatal(err)
	}
	r.run(29*time.Minute + 30*time.Second)
	if r.shade != nil {
		t.Fatal("ek süre erken bitti")
	}
	r.run(time.Minute)
	if r.shade == nil {
		t.Fatal("ek süre bitince kararmadı")
	}
	// Yarın geçmez.
	r.run(12 * time.Hour)
	if x := r.rule(); x.Extra != 0 || x.Ask != nil || r.of(kid).Used > 32*time.Minute {
		t.Fatalf("ertesi gün %+v", x)
	}
}

func TestDeniedAsk(t *testing.T) {
	r := newRig(t)
	id := r.limit(60, ActionLock)
	r.run(time.Minute)
	r.act.Ask = id // uyarıdaki düğme
	r.run(tickEvery)
	r.act.Ask = 0
	q := r.rule().Ask
	if q == nil {
		t.Fatal("uyarıdan istek gelmedi")
	}
	r.notices = nil
	before := r.rule().Remaining
	if err := r.Answer(kid, id, q.ID, 0); err != nil {
		t.Fatal(err)
	}
	if x := r.rule(); x.Remaining != before || x.Ask.State != AskDenied {
		t.Fatalf("%+v", x)
	}
	r.setLocked(1, true)
	r.run(time.Minute)
	if len(r.notices) != 0 {
		t.Fatal("kilitli ekranda yanıt gösterildi")
	}
	r.setLocked(1, false)
	r.run(tickEvery)
	if len(r.notices) != 1 || r.notices[0].Kind != NoticeDenied {
		t.Fatalf("yanıt %+v", r.notices)
	}
	r.run(askAgain)
	if again := r.ask(); again.ID == q.ID || again.State != AskPending {
		t.Fatalf("yeniden istenemedi: %+v", again)
	}
}

func TestAskRules(t *testing.T) {
	r := newRig(t)
	id := r.limit(60, ActionLock)
	if err := r.Ask(parent, id); !errors.Is(err, ErrUnknown) {
		t.Error("başka hesabın kuralı için istek", err)
	}
	if err := r.Ask("", id+9); !errors.Is(err, ErrUnknown) {
		t.Error(err)
	}
	q := r.ask()
	if err := r.Answer(kid, id, q.ID+1, 15); !errors.Is(err, ErrAnswered) {
		t.Error("eski istek yanıtlandı", err)
	}
	// Bekleyen istek varken uyarıda düğme çıkmaz.
	r.notices = nil
	r.run(51 * time.Minute)
	if len(r.notices) != 1 || r.notices[0].Ask != 0 {
		t.Errorf("uyarı %+v", r.notices)
	}
	if err := r.Remove(kid, id); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if r.count(EventAskDone) != 1 {
		t.Error("kaldırılan kuralın isteği kapanmadı")
	}
	id = r.limit(60, ActionLock)
	r.run(tickEvery)
	r.sessions = nil
	r.run(tickEvery)
	if err := r.Ask("", id); !errors.Is(err, ErrUnknown) {
		t.Error("ekranda olmayan hesap istedi", err)
	}
}

// Gece yarısından sonra gelen onay ne bugüne ne düne süre ekler.
func TestAskExpiresAtMidnight(t *testing.T) {
	r := newRig(t)
	id := r.limit(20, ActionWarn)
	r.wall = r.wall.Add(11*time.Hour + 55*time.Minute - 5*time.Second) // 23:55
	r.up += 11 * time.Hour
	r.run(tickEvery)
	q := r.ask()
	if q.Day != "2027-01-10" {
		t.Fatal(q.Day)
	}
	r.wall, r.up, r.awake = r.wall.Add(6*time.Minute), r.up+6*time.Minute, r.awake+6*time.Minute
	if err := r.Answer(kid, id, q.ID, 60); !errors.Is(err, ErrAnswered) {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if x := r.rule(); x.Extra != 0 || x.Ask != nil || r.count(EventAskDone) != 1 {
		t.Fatalf("%+v", x)
	}
}

func TestAskSurvivesRestart(t *testing.T) {
	r := newRig(t)
	id := r.limit(20, ActionWarn)
	q := r.ask()
	r.open()
	r.events = nil
	r.resend()
	if len(r.events) != 1 || r.events[0].Ask != q.ID || !r.events[0].Again {
		t.Fatalf("istek yeniden duyurulmadı: %+v", r.events)
	}
	r.tick(context.Background())
	if err := r.Answer(kid, id, q.ID, 15); err != nil {
		t.Fatal(err)
	}
	r.open()
	r.tick(context.Background())
	if x := r.rule(); x.Remaining < 34*time.Minute || x.Ask == nil || x.Ask.State != AskGranted || x.Ask.Minutes != 15 {
		t.Fatalf("yeniden açılınca %+v", x)
	}
	// Sınırı değiştirmek verilen ek süreyi silmez.
	r.limit(30, ActionWarn)
	if x := r.rule(); x.Extra != 15*time.Minute {
		t.Fatalf("ek süre %v", x.Extra)
	}
}

func TestExtraIsPerRule(t *testing.T) {
	r := newRig(t)
	r.listed = map[string]App{game.Keys[0]: game}
	r.front(game)
	whole := r.limit(60, ActionLock)
	app := r.saveApp(game.Keys[0], 30, ActionLock)
	if err := r.Ask(kid, app); err != nil {
		t.Fatal(err)
	}
	for _, x := range r.of(kid).Rules {
		if x.ID == app {
			if err := r.Answer(kid, app, x.Ask.ID, 60); err != nil {
				t.Fatal(err)
			}
		}
	}
	for _, x := range r.of(kid).Rules {
		if x.ID == whole && x.Remaining > 60*time.Minute {
			t.Error("ek süre bilgisayar sınırına da eklendi")
		}
		if x.ID == app && x.Remaining < 89*time.Minute {
			t.Errorf("uygulama %v", x.Remaining)
		}
	}
	r.run(62 * time.Minute)
	if r.locks == 0 {
		t.Error("bilgisayar sınırı uygulanmadı")
	}
}
