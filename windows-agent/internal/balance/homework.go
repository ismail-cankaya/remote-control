package balance

import (
	"encoding/json"
	"errors"
	"slices"
	"time"
)

// Ödev saati (5.6.11, ADR-0080): seçilen saatlerde yalnız "ders" kategorisindeki uygulamalar
// açılır. Karartma kapalı uygulamanınki gibidir (gate.go).

// HomeworkState, ödev saatinin şu anki durumudur.
type HomeworkState struct {
	Windows []Window
	On      bool      // şu an sürüyor
	Until   time.Time // On: biteceği an, hesabın diliminde
	Skipped bool      // bugün uygulanmıyor
}

// homeworkState: tatillerde kullanım saatlerindeki gibi hafta sonunun saatleri geçer. e.mu altında.
func (e *Engine) homeworkState(a *account, wall time.Time) HomeworkState {
	h := HomeworkState{Windows: a.homework, Skipped: a.homeworkSkip != "" && a.homeworkSkip == a.day}
	if len(a.homework) == 0 || h.Skipped {
		return h
	}
	r, now := Rule{Hours: a.homework, cal: e.holidays}, e.local(a, wall)
	t := now
	for t.Sub(now) < horizon {
		if in, _ := r.inside(t); !in {
			break
		}
		h.On, t = true, r.edge(t)
	}
	h.Until = t
	return h
}

// distracts: ödev saatinde kapalı uygulama. İzinli listesine bakılmaz: orada oyun da olabilir.
func (a *account) distracts(front *App, awake time.Duration) bool {
	return front != nil && front.Category != CategoryStudy && !front.System && a.exemptApp(front) == nil && !a.passed(front, awake)
}

// SetHomework ödev saatlerini değiştirir; boş liste kaldırır.
func (e *Engine) SetHomework(sid string, windows []Window) error {
	if len(windows) > maxWindows || slices.ContainsFunc(windows, func(w Window) bool { return !w.valid() }) {
		return ErrInvalid
	}
	return e.changeGate(sid, func(a *account, list []Account) error {
		if len(windows) > 0 {
			if err := e.canGate(a, list); err != nil {
				return err
			}
			if len(a.rules) == 0 && len(a.homework) == 0 { // saat dilimini değiştirmek saatleri kaydırmasın
				a.zone = e.o.Zone()
			}
		}
		if err := e.s.saveHomework(a, windows, a.homeworkSkip); err != nil {
			return err
		}
		a.homework = slices.Clone(windows)
		return nil
	})
}

// SkipHomework ödev saatini yalnız bugün için kapatır ya da yeniden açar.
func (e *Engine) SkipHomework(sid string, on bool) error {
	return e.changeGate(sid, func(a *account, _ []Account) error {
		day := ""
		if on {
			e.roll(a, e.o.Now().Round(0))
			day = a.day
		}
		if err := e.s.saveHomework(a, a.homework, day); err != nil {
			return err
		}
		a.homeworkSkip = day
		return nil
	})
}

func (s store) saveHomework(a *account, windows []Window, skip string) error {
	raw := ""
	if len(windows) > 0 {
		b, err := json.Marshal(windows)
		if err != nil {
			return err
		}
		raw = string(b)
	}
	err := s.saveAccount(a)
	if err == nil {
		_, err = s.db.Exec(`UPDATE balance_accounts SET homework = ?, homework_skip = ? WHERE sid = ?`, raw, skip, a.sid)
	}
	return err
}

func (s store) loadHomework(accounts map[string]*account) (err error) {
	rows, err := s.db.Query(`SELECT sid, homework, homework_skip FROM balance_accounts`)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var sid, raw, skip string
		if err := rows.Scan(&sid, &raw, &skip); err != nil {
			return err
		}
		a := accounts[sid]
		if a == nil {
			continue
		}
		a.homeworkSkip = skip
		if raw != "" {
			if err := json.Unmarshal([]byte(raw), &a.homework); err != nil {
				return err
			}
		}
	}
	return rows.Err()
}
