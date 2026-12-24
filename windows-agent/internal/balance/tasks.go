package balance

import (
	"errors"
	"slices"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"
)

// Görevler ve kazanılan süre (5.6.14, ADR-0083): ebeveyn görev ve süresini yazar, çocuk bitirince
// bildirir, süre ebeveyn onaylayınca bugünün sınırına eklenir.

const (
	TaskWaiting = "waiting" // çocuk bitirdi dedi, onay bekliyor
	TaskDone    = "done"    // bugün onaylandı
	TaskDenied  = "denied"  // bugün onaylanmadı; yeniden bildirilebilir

	maxTasks     = 20
	maxTaskName  = 60
	minTaskBonus = 5
	maxTaskBonus = 120
	// firstTask, görev numaraları öteki isteklerinkiyle çakışmasın.
	firstTask = 2_000_000_000
)

// ErrNoLimit: sürenin ekleneceği sınır yok.
var ErrNoLimit = errors.New("balance: sürenin ekleneceği sınır yok")

// Task, bir hesabın görevidir.
type Task struct {
	ID      int64
	Name    string
	Minutes int
	Daily   bool   // her gün yeniden yapılabilir; değilse onaylanınca silinir
	App     string // sürenin eklendiği uygulama ya da kategori sınırı; boş: bilgisayarın günlük sınırı
	State   string
	Day     string // TaskDone ve TaskDenied'ın günü
}

// today: dünkü sonuç bugün geçmez, bekleyen bildirim yanıtlanana dek durur.
func (t Task) today(day string) Task {
	if t.State != TaskWaiting && t.Day != day {
		t.State, t.Day = "", ""
	}
	return t
}

func (t Task) valid() bool {
	return t.Name != "" && utf8.RuneCountInString(t.Name) <= maxTaskName && !strings.ContainsFunc(t.Name, unicode.IsControl) &&
		t.Minutes >= minTaskBonus && t.Minutes <= maxTaskBonus
}

func (a *account) task(id int64) int {
	return slices.IndexFunc(a.tasks, func(t Task) bool { return t.ID == id })
}

// taskRule, görevin süresinin eklendiği kuraldır; yoksa nil.
func (a *account) taskRule(app string) *Rule {
	i := slices.IndexFunc(a.rules, func(r Rule) bool {
		return app == "" && r.whole() && !r.hours() || app != "" && !r.whole() && r.App.Keys[0] == app
	})
	if i < 0 {
		return nil
	}
	return &a.rules[i]
}

// SaveTask görevi ekler (ID 0) ya da değiştirir.
func (e *Engine) SaveTask(sid string, t Task) error {
	t.Name = strings.TrimSpace(t.Name)
	if !t.valid() {
		return ErrInvalid
	}
	return e.changeGate(sid, func(a *account, _ []Account) error {
		if a.taskRule(t.App) == nil {
			return ErrNoLimit
		}
		i := a.task(t.ID)
		switch {
		case t.ID == 0 && len(a.tasks) >= maxTasks:
			return ErrTooMany
		case t.ID != 0 && i < 0:
			return ErrUnknown
		case i >= 0:
			t.State, t.Day = a.tasks[i].State, a.tasks[i].Day
		}
		if err := e.s.saveTask(a.sid, &t); err != nil {
			return err
		}
		if i >= 0 {
			a.tasks[i] = t
		} else {
			a.tasks = append(a.tasks, t)
		}
		return nil
	})
}

// RemoveTask görevi siler; bekleyen bildirim düşer.
func (e *Engine) RemoveTask(sid string, id int64) error {
	return e.changeGate(sid, func(a *account, _ []Account) error { return e.dropTask(a, id) })
}

func (e *Engine) dropTask(a *account, id int64) error {
	i := a.task(id)
	if i < 0 {
		return ErrUnknown
	}
	if _, err := e.s.db.Exec(`DELETE FROM balance_tasks WHERE id = ?`, id); err != nil {
		return err
	}
	if a.tasks[i].State == TaskWaiting {
		e.gone = append(e.gone, id)
	}
	a.tasks = slices.Delete(a.tasks, i, i+1)
	return nil
}

// FinishTask, ekrandaki hesabın görevi bitirdiğini bildirir; süre onaya kadar eklenmez.
func (e *Engine) FinishTask(id int64) error {
	awake := e.o.Awake()
	e.mu.Lock()
	x, err := func() (*Event, error) {
		for _, l := range e.live {
			a := e.who(l.sid)
			if a == nil || a.task(id) < 0 {
				continue
			}
			e.roll(a, e.o.Now().Round(0))
			t := a.tasks[a.task(id)].today(a.day)
			switch t.State {
			case TaskWaiting:
				return nil, nil
			case TaskDone:
				return nil, ErrAnswered
			}
			if at, ok := e.askedAt[id]; ok && awake-at < askAgain {
				return nil, ErrTooSoon
			}
			t.State, t.Day = TaskWaiting, a.day
			if err := e.s.saveTask(a.sid, &t); err != nil {
				return nil, err
			}
			a.tasks[a.task(id)] = t
			return &Event{Kind: EventAsk, Account: a.name, Ask: id, Task: t.Name}, nil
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

// AnswerTask görevi onaylar ya da reddeder. Çocuk bildirmeden de onaylanabilir: süresi dolup ekranı
// kararan çocuk düğmeye basamaz. Onay süreyi bugünün sınırına ekler; günde bir kez olur.
func (e *Engine) AnswerTask(sid string, id int64, allow bool) error {
	return e.changeGate(sid, func(a *account, _ []Account) error {
		i := a.task(id)
		if i < 0 {
			return ErrAnswered // onaylanan tek seferlik görev silinir
		}
		wall := e.o.Now().Round(0)
		e.roll(a, wall)
		t := a.tasks[i].today(a.day)
		if t.State == TaskDone || !allow && t.State != TaskWaiting {
			return ErrAnswered
		}
		waiting := t.State == TaskWaiting
		n := &Notice{Kind: NoticeDenied}
		t.State, t.Day = TaskDenied, a.day
		var r *Rule
		var next Rule
		if allow {
			if r = a.taskRule(t.App); r == nil {
				return ErrNoLimit
			}
			t.State, next = TaskDone, *r
			n = &Notice{Kind: NoticeGranted, App: r.App.Name, Left: e.grant(a, &next, wall, time.Duration(t.Minutes)*time.Minute)}
		}
		if err := e.s.answerTask(a, t, next); err != nil {
			return err
		}
		if waiting {
			e.gone = append(e.gone, id)
		}
		e.askedAt[id] = e.o.Awake()
		if a.tasks[i] = t; allow && !t.Daily {
			a.tasks = slices.Delete(a.tasks, i, i+1)
		}
		if allow {
			*r = next
			e.settle(a, r.ID)
			e.logExtra(a, r.App.Name, n.Left)
		}
		a.reply = n
		return nil
	})
}

func (s store) saveTask(sid string, t *Task) error {
	if t.ID == 0 {
		return s.db.QueryRow(`INSERT INTO balance_tasks (sid, name, minutes, daily, app, state, day) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id`,
			sid, t.Name, t.Minutes, t.Daily, t.App, t.State, t.Day).Scan(&t.ID)
	}
	_, err := s.db.Exec(`UPDATE balance_tasks SET name = ?, minutes = ?, daily = ?, app = ?, state = ?, day = ? WHERE id = ?`,
		t.Name, t.Minutes, t.Daily, t.App, t.State, t.Day, t.ID)
	return err
}

// answerTask görevi ve onaylandıysa kuralın ek süresini birlikte yazar: yarıda kalan yazma süreyi
// iki kez verdirmesin.
func (s store) answerTask(a *account, t Task, r Rule) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if t.State == TaskDone && !t.Daily {
		_, err = tx.Exec(`DELETE FROM balance_tasks WHERE id = ?`, t.ID)
	} else {
		_, err = tx.Exec(`UPDATE balance_tasks SET state = ?, day = ? WHERE id = ?`, t.State, t.Day, t.ID)
	}
	if err == nil && t.State == TaskDone {
		_, err = tx.Exec(`UPDATE balance_rules SET extra_day = ?, extra_ms = ? WHERE id = ?`, r.ExtraDay, r.Extra.Milliseconds(), r.ID)
	}
	if err != nil {
		return err
	}
	return tx.Commit()
}

func (s store) loadTasks(accounts map[string]*account) (err error) {
	rows, err := s.db.Query(`SELECT sid, id, name, minutes, daily, app, state, day FROM balance_tasks ORDER BY id`)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var sid string
		var t Task
		if err := rows.Scan(&sid, &t.ID, &t.Name, &t.Minutes, &t.Daily, &t.App, &t.State, &t.Day); err != nil {
			return err
		}
		if a := accounts[sid]; a != nil {
			a.tasks = append(a.tasks, t)
		}
	}
	return rows.Err()
}
