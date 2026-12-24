package balance

import (
	"slices"
	"time"
)

// Ek süre isteğinin durumu.
const (
	AskPending = "pending"
	AskGranted = "granted"
	AskDenied  = "denied"
)

// askAgain: yanıttan sonra yeni istek için geçmesi gereken süre.
const askAgain = 5 * time.Minute

// extraMinutes verilebilecek ek sürelerdir; 0 reddetmektir.
var extraMinutes = []int{0, 15, 30, 60}

// Ask, bir kuralın bugünkü ek süre isteğidir.
type Ask struct {
	ID      int64
	Rule    int64
	Day     string
	At      time.Time
	State   string
	Minutes int // verilen süre
}

// askable, uyarıda ek süre istenebilecek kuraldır; istek bekliyorsa 0.
func (a *account) askable(rule int64) int64 {
	if a.asks[rule].State == AskPending {
		return 0
	}
	return rule
}

// resend, servis başlarken bekleyen istekleri yeniden duyurur.
func (e *Engine) resend() {
	e.mu.Lock()
	var out []Event
	for _, a := range e.accounts {
		for _, t := range a.tasks {
			if t.State == TaskWaiting {
				out = append(out, Event{Kind: EventAsk, Account: a.name, Ask: t.ID, Task: t.Name, Again: true})
			}
		}
		for _, q := range a.wants {
			out = append(out, Event{Kind: EventAsk, Account: a.name, App: q.Name, Ask: q.ID, NewApp: true, Again: true})
		}
		for _, q := range a.asks {
			if r := a.rule(q.Rule); q.State == AskPending && r != nil {
				out = append(out, Event{Kind: EventAsk, Account: a.name, App: r.App.Name, Hours: r.hours(), Ask: q.ID, Again: true})
			}
		}
	}
	e.mu.Unlock()
	for _, x := range out {
		e.event(x)
	}
}

func (e *Engine) askFrom(sid string, rule int64) {
	if err := e.Ask(sid, rule); err != nil {
		e.o.Log.Info("ek süre isteği alınmadı", "err", err)
	}
}

// Ask ekrandaki hesabın kuralına ek süre ister. sid boşsa kuralın hesabıdır. Bekleyen istek
// varken yenisi açılmaz.
func (e *Engine) Ask(sid string, rule int64) error {
	awake := e.o.Awake()
	e.mu.Lock()
	x, err := func() (*Event, error) {
		for _, a := range e.accounts {
			r := a.rule(rule)
			if r == nil {
				continue
			}
			onScreen := false
			for _, l := range e.live {
				onScreen = onScreen || e.who(l.sid) == a
			}
			if sid != "" && e.who(sid) != a || !onScreen {
				return nil, ErrUnknown
			}
			if a.asks[rule].State == AskPending {
				return nil, nil
			}
			if at, ok := e.askedAt[rule]; ok && awake-at < askAgain {
				return nil, ErrTooSoon
			}
			q := Ask{Rule: rule, Day: a.day, At: e.o.Now().Round(0), State: AskPending}
			if err := e.s.addAsk(a.sid, &q); err != nil {
				return nil, err
			}
			a.asks[rule] = q
			return &Event{Kind: EventAsk, Account: a.name, App: r.App.Name, Hours: r.hours(), Ask: q.ID}, nil
		}
		return nil, ErrUnknown
	}()
	e.mu.Unlock()
	if x != nil {
		e.event(*x)
		e.changed()
	}
	return err
}

// Answer isteği yanıtlar: minutes 0 reddeder; 15, 30 ya da 60 o andan sonra o kadar süre verir.
// Aynı isteğe ikinci yanıt ve gününden sonra gelen yanıt ErrAnswered döner.
func (e *Engine) Answer(sid string, rule, ask int64, minutes int) error {
	if !slices.Contains(extraMinutes, minutes) {
		return ErrInvalid
	}
	err := e.change(sid, rule, func(a *account, r *Rule) error {
		wall := e.o.Now().Round(0)
		e.roll(a, wall)
		q := a.asks[rule]
		if q.ID != ask || q.State != AskPending || q.Day != a.day {
			return ErrAnswered
		}
		next, n := *r, Notice{Kind: NoticeDenied, App: r.App.Name, Hours: r.hours()}
		q.State, q.Minutes = AskDenied, minutes
		if minutes > 0 {
			d := time.Duration(minutes) * time.Minute
			q.State = AskGranted
			d = e.grant(a, &next, wall, d)
			n.Kind, n.Left = NoticeGranted, d
		}
		if err := e.s.answer(next, q); err != nil {
			return err
		}
		*r, a.asks[rule], a.reply = next, q, &n
		e.askedAt[rule] = e.o.Awake()
		e.logExtra(a, r.App.Name, n.Left)
		if minutes > 0 { // yeni süre bitince yeniden uyarılsın
			delete(a.warned, rule)
			delete(a.told, rule)
		}
		return nil
	})
	if err == nil {
		e.event(Event{Kind: EventAskDone, Ask: ask})
	}
	return err
}

// grant kurala d kadar süre ekler ve eklenen süreyi döner. e.mu altında çağrılır.
func (e *Engine) grant(a *account, r *Rule, wall time.Time, d time.Duration) time.Duration {
	r.cal = e.holidays
	over := max(e.usedFor(a, *r)-r.allowed(a.day), 0)
	if r.ExtraDay != a.day {
		r.ExtraDay, r.Extra = a.day, 0
	}
	if r.hours() {
		d = e.extend(a, r, wall, d)
		r.Extra += d
	} else { // dolduktan sonra geçen uyarı süresi eklenen süreden düşmez
		r.Extra += over + d
	}
	return d
}

// dropAsks gün değişince istekleri düşürür. e.mu altında çağrılır.
func (e *Engine) dropAsks(a *account) {
	for _, q := range a.asks {
		if q.State == AskPending {
			e.gone = append(e.gone, q.ID)
		}
	}
	clear(a.asks)
	a.reply = nil
	if err := e.s.clearAsks(a.sid, a.day); err != nil {
		e.o.Log.Warn("eski istekler silinemedi", "err", err)
	}
}

func (s store) loadAsks(accounts map[string]*account) error {
	rows, err := s.db.Query(`SELECT sid, id, rule, day, at, state, minutes FROM balance_asks ORDER BY id`)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var sid string
		var at int64
		var q Ask
		if err := rows.Scan(&sid, &q.ID, &q.Rule, &q.Day, &at, &q.State, &q.Minutes); err != nil {
			return err
		}
		q.At = time.UnixMilli(at)
		if a := accounts[sid]; a != nil && a.day == q.Day {
			a.asks[q.Rule] = q
		}
	}
	return rows.Err()
}

func (s store) addAsk(sid string, q *Ask) error {
	return s.db.QueryRow(`INSERT INTO balance_asks (sid, rule, day, at, state) VALUES (?, ?, ?, ?, ?) RETURNING id`,
		sid, q.Rule, q.Day, q.At.UnixMilli(), q.State).Scan(&q.ID)
}

// answer yanıtı ve eklenen süreyi birlikte yazar.
func (s store) answer(r Rule, q Ask) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.Exec(`UPDATE balance_asks SET state = ?, minutes = ? WHERE id = ? AND state = ?`, q.State, q.Minutes, q.ID, AskPending)
	if err != nil {
		return err
	}
	if n, err := res.RowsAffected(); err != nil || n != 1 {
		return ErrAnswered
	}
	if _, err := tx.Exec(`UPDATE balance_rules SET extra_day = ?, extra_ms = ?, until_ms = ? WHERE id = ?`, r.ExtraDay, r.Extra.Milliseconds(), untilMs(r), r.ID); err != nil {
		return err
	}
	return tx.Commit()
}

func (s store) moveAsks(sid, day string) error {
	_, err := s.db.Exec(`UPDATE balance_asks SET day = ? WHERE sid = ?`, day, sid)
	return err
}

func (s store) clearAsks(sid, day string) error {
	_, err := s.db.Exec(`DELETE FROM balance_asks WHERE sid = ? AND day <> ?`, sid, day)
	return err
}
