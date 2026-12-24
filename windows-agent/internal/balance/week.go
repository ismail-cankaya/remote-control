package balance

import (
	"errors"
	"slices"
	"time"
)

// Haftalık özet (5.6.12, ADR-0081): yedi günün kullanımı, ek süreleri ve servisin kapalı kaldığı
// süre. Yeni bir şey izlenmez; süre sınırının tuttuğu kayıtlardan çıkarılır.

const (
	weekDays = 7
	// MaxWeeksBack, geriye bakılabilen haftadır; kayıtlar keepDays durur.
	MaxWeeksBack = keepDays/weekDays - 1
	maxWeekApps  = 15
)

// DayUse, bir günün özetidir.
type DayUse struct {
	Day   string
	Used  time.Duration
	Extra time.Duration // o gün verilen ek süreler
	Off   time.Duration // servis kapalıydı: kullanım eksik olabilir
}

// Week, Days'in sonuncusuyla biten yedi gündür.
type Week struct {
	Days       []DayUse
	Apps       []AppUse
	Categories map[string]time.Duration
	Previous   time.Duration // önceki yedi günün toplamı
}

// Week hesabın back hafta önceki yedi gününü özetler; 0: bugün biten.
func (e *Engine) Week(sid string, back int) (Week, error) {
	if back < 0 || back > MaxWeeksBack {
		return Week{}, ErrInvalid
	}
	list, err := e.o.Accounts()
	if err != nil {
		return Week{}, err
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	a, now := e.accounts[sid], e.o.Now().Round(0)
	if a == nil {
		i := slices.IndexFunc(list, func(x Account) bool { return x.SID == sid })
		if i < 0 {
			return Week{}, ErrUnknown
		}
		a = newAccount(sid, list[i].Name)
	}
	e.roll(a, now)
	e.flush(a)
	last, err := time.Parse(dayFormat, a.day)
	if err != nil {
		return Week{}, err
	}
	last = last.AddDate(0, 0, -weekDays*back)
	first := last.AddDate(0, 0, 1-weekDays)
	w := Week{Categories: map[string]time.Duration{}}
	for i := range weekDays {
		w.Days = append(w.Days, DayUse{Day: first.AddDate(0, 0, i).Format(dayFormat)})
	}
	day := func(d string) *DayUse {
		i := slices.IndexFunc(w.Days, func(x DayUse) bool { return x.Day == d })
		if i < 0 {
			return nil
		}
		return &w.Days[i]
	}
	from, to := w.Days[0].Day, w.Days[weekDays-1].Day
	apps := map[string]time.Duration{}
	if err := e.s.eachDay(`SELECT day, app, ms FROM balance_usage WHERE sid = ? AND day BETWEEN ? AND ?`, sid, from, to, func(d, app string, t time.Duration) {
		if app != "" {
			apps[app] += t
		} else if x := day(d); x != nil {
			x.Used = t
		}
	}); err != nil {
		return Week{}, err
	}
	if err := e.s.eachDay(`SELECT day, app, ms FROM balance_usage WHERE sid = ? AND day BETWEEN ? AND ? AND app = ''`, sid,
		first.AddDate(0, 0, -weekDays).Format(dayFormat), first.AddDate(0, 0, -1).Format(dayFormat), func(_, _ string, t time.Duration) { w.Previous += t }); err != nil {
		return Week{}, err
	}
	if err := e.s.eachDay(`SELECT day, app, ms FROM balance_extra WHERE sid = ? AND day BETWEEN ? AND ?`, sid, from, to, func(d, _ string, t time.Duration) {
		if x := day(d); x != nil {
			x.Extra += t
		}
	}); err != nil {
		return Week{}, err
	}
	offs, err := e.s.offs()
	if err != nil {
		return Week{}, err
	}
	for _, o := range offs {
		for t := e.local(a, o.at.Add(-o.off)); o.off > 0; { // gece yarısından bölünür
			next := time.Date(t.Year(), t.Month(), t.Day()+1, 0, 0, 0, 0, time.UTC)
			part := min(o.off, next.Sub(t))
			if x := day(t.Format(dayFormat)); x != nil {
				x.Off += part
			}
			o.off -= part
			t = next
		}
	}
	for _, u := range e.useList(a, apps) {
		if u.Category != "" {
			w.Categories[u.Category] += u.Used
		}
		w.Apps = append(w.Apps, u)
	}
	w.Apps = w.Apps[:min(len(w.Apps), maxWeekApps)]
	return w, nil
}

// logExtra verilen ek süreyi özet için yazar. e.mu altında.
func (e *Engine) logExtra(a *account, app string, d time.Duration) {
	if d <= 0 {
		return
	}
	if err := e.s.addExtra(a.sid, a.day, app, d); err != nil {
		e.o.Log.Warn("ek süre özete yazılamadı", "err", err)
	}
}

func (s store) addExtra(sid, day, app string, d time.Duration) error {
	if t, err := time.Parse(dayFormat, day); err == nil {
		if _, err := s.db.Exec(`DELETE FROM balance_extra WHERE day < ?`, t.AddDate(0, 0, -keepDays).Format(dayFormat)); err != nil {
			return err
		}
	}
	_, err := s.db.Exec(`INSERT INTO balance_extra (sid, day, app, ms) VALUES (?, ?, ?, ?)
		ON CONFLICT (sid, day, app) DO UPDATE SET ms = ms + excluded.ms`, sid, day, app, d.Milliseconds())
	return err
}

func (s store) eachDay(query, sid, from, to string, f func(day, app string, d time.Duration)) (err error) {
	rows, err := s.db.Query(query, sid, from, to)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var day, app string
		var ms int64
		if err := rows.Scan(&day, &app, &ms); err != nil {
			return err
		}
		f(day, app, time.Duration(ms)*time.Millisecond)
	}
	return rows.Err()
}

type offTime struct {
	at  time.Time // servisin yeniden başladığı an
	off time.Duration
}

func (s store) offs() (out []offTime, err error) {
	rows, err := s.db.Query(`SELECT at, ms FROM balance_off`)
	if err != nil {
		return nil, err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var at, ms int64
		if err := rows.Scan(&at, &ms); err != nil {
			return nil, err
		}
		out = append(out, offTime{time.UnixMilli(at), time.Duration(ms) * time.Millisecond})
	}
	return out, rows.Err()
}
