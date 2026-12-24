package balance

import (
	"context"
	"errors"
	"slices"
	"time"
)

// Yeni uygulama onayı (5.6.9, ADR-0078): GateApprove açılırken bilgisayarda olan uygulamalar
// bilinir ve açılır; sonradan gelen, ebeveyn izin verene dek kapalıdır. Listede olmayan kapalı
// uygulama için karartma ekranından izin istenir.

const (
	// GateApprove: listede olmayan uygulama, bu durum seçilirken yoksa kapalı.
	GateApprove = "approve"

	// AppAsked ve AppClosed, kapalı uygulamanın karartma ekranındaki istek durumudur (Shade.Ask):
	// istek bekliyor; ebeveyn engelledi, istenemez. Boş: istenebilir.
	appAsked  = AskPending
	appClosed = "closed"

	// maxWants bir hesabın bekleyen izin isteğidir.
	maxWants = 20
	// firstWant, izin isteklerinin numarası ek süre isteklerininkiyle çakışmasın.
	firstWant = 1_000_000_000

	installedTime = 20 * time.Second
)

// AppAsk, bir uygulama için bekleyen izin isteğidir.
type AppAsk struct {
	ID int64
	App
	At time.Time
}

// isKnown: uygulama onay açılırken bilgisayardaydı. Asıl adı bilinen bir uygulamanın adlarından
// biriyse yeter; yardımcı kapalıyken yalnız dosyanın adı okunur.
func (a *account) isKnown(front *App) bool { return a.known[front.Keys[0]] }

func (a *account) want(front *App) int {
	return slices.IndexFunc(a.wants, func(q AppAsk) bool { return slices.Contains(front.Keys, q.Keys[0]) })
}

// appShade kapalı uygulamanın karartma ekranıdır.
func (a *account) appShade(front *App) *Shade {
	v := &Shade{App: front.Name, Blocked: true}
	switch {
	case a.listed(front) == AppBlocked:
		v.Ask = appClosed
	case a.want(front) >= 0:
		v.Ask = appAsked
	}
	return v
}

// installed, bilgisayarda yüklü ve daha önce kullanılmış uygulamaların adlarıdır.
func (e *Engine) installed(ctx context.Context) ([]string, error) {
	if e.o.Installed == nil {
		return nil, ErrNoApp
	}
	c, cancel := context.WithTimeout(ctx, installedTime)
	defer cancel()
	list, err := e.o.Installed(c)
	if err != nil || len(list) == 0 {
		e.o.Log.Info("yüklü uygulamalar okunamadı", "err", err)
		return nil, ErrNoApp
	}
	var keys []string
	add := func(a App) {
		for _, k := range a.Keys {
			if k != "" {
				keys = append(keys, k)
			}
		}
	}
	for _, a := range list {
		add(a)
	}
	e.mu.Lock()
	for _, a := range e.apps {
		add(a)
	}
	e.mu.Unlock()
	slices.Sort(keys)
	return slices.Compact(keys), nil
}

// askApp ekranda kapalı duran uygulama için izin ister. e.mu altında çağrılmaz.
func (e *Engine) askApp(session uint32) {
	var x *Event
	e.mu.Lock()
	if l := e.live[session]; l != nil && l.blocked != nil {
		if a := e.who(l.sid); a != nil && a.listed(l.blocked) == "" && a.want(l.blocked) < 0 && len(a.wants) < maxWants {
			q := AppAsk{App: App{Keys: l.blocked.Keys, Name: l.blocked.Name}, At: e.o.Now().Round(0)}
			if err := e.s.addWant(a.sid, &q); err != nil {
				e.o.Log.Error("izin isteği yazılamadı", "err", err)
			} else {
				a.wants = append(a.wants, q)
				x = &Event{Kind: EventAsk, Account: a.name, App: q.Name, Ask: q.ID, NewApp: true}
			}
		}
	}
	e.mu.Unlock()
	if x != nil {
		e.event(*x)
		e.changed()
	}
}

// AnswerApp izin isteğini yanıtlar: uygulama izinlilere ya da engellilere girer.
func (e *Engine) AnswerApp(sid string, ask int64, allow bool) error {
	err := e.changeGate(sid, func(a *account, _ []Account) error {
		i := slices.IndexFunc(a.wants, func(q AppAsk) bool { return q.ID == ask })
		if i < 0 {
			return ErrAnswered
		}
		x := GatedApp{a.wants[i].App, AppBlocked}
		if allow {
			x.Rule = AppAllowed
		}
		return e.putApp(a, x)
	})
	return err
}

// dropWants koşula uyan istekleri siler; tick duyurur. e.mu altında.
func (e *Engine) dropWants(a *account, f func(AppAsk) bool) error {
	for _, q := range a.wants {
		if !f(q) {
			continue
		}
		if err := e.s.dropWant(q.ID); err != nil {
			return err
		}
		e.gone = append(e.gone, q.ID)
	}
	a.wants = slices.DeleteFunc(a.wants, f)
	return nil
}

func (s store) addWant(sid string, q *AppAsk) error {
	return s.db.QueryRow(`INSERT INTO balance_app_asks (sid, app, name, keys, at) VALUES (?, ?, ?, ?, ?) RETURNING id`,
		sid, q.Keys[0], q.Name, encodeKeys(q.Keys), q.At.UnixMilli()).Scan(&q.ID)
}

func (s store) dropWant(id int64) error {
	_, err := s.db.Exec(`DELETE FROM balance_app_asks WHERE id = ?`, id)
	return err
}

// saveKnown hesabın bildiği uygulamaları değiştirir.
func (s store) saveKnown(sid string, keys []string) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(`DELETE FROM balance_known_apps WHERE sid = ?`, sid); err != nil {
		return err
	}
	for _, k := range keys {
		if _, err := tx.Exec(`INSERT OR IGNORE INTO balance_known_apps (sid, app) VALUES (?, ?)`, sid, k); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s store) loadNewApps(accounts map[string]*account) (err error) {
	rows, err := s.db.Query(`SELECT sid, app FROM balance_known_apps`)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var sid, app string
		if err := rows.Scan(&sid, &app); err != nil {
			return err
		}
		if a := accounts[sid]; a != nil {
			a.known[app] = true
		}
	}
	if err := rows.Err(); err != nil {
		return err
	}
	asks, err := s.db.Query(`SELECT id, sid, app, name, keys, at FROM balance_app_asks ORDER BY id`)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, asks.Close()) }()
	for asks.Next() {
		var q AppAsk
		var sid, app, keys string
		var at int64
		if err := asks.Scan(&q.ID, &sid, &app, &q.Name, &keys, &at); err != nil {
			return err
		}
		q.Keys, q.At = decodeKeys(app, keys), time.UnixMilli(at)
		if a := accounts[sid]; a != nil {
			a.wants = append(a.wants, q)
		}
	}
	return asks.Err()
}
