package balance

import (
	"database/sql"
	"errors"
	"slices"
	"time"

	"remotecontrol/windows-agent/internal/authz"
)

// Telefondan hızlı işlemler (5.6.7, ADR-0076): ara ver, devam et ve istek gelmeden süre ver. Yetkiyi
// her işlemde çağıran denetler.

// Pause hesabın ekranını kural beklemeden karartır; on false olunca, ekranda parolayla
// açılınca ya da gün değişince biter. Yalnız sınırı olan, ortak ya da çocuk hesabında.
func (e *Engine) Pause(sid string, on bool) error {
	e.mu.Lock()
	err := func() error {
		a := e.accounts[sid]
		if a == nil || on && !a.pausable() {
			return ErrUnknown
		}
		return e.setPaused(a, on)
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

// pausable: ara verilebilen hesap; ötekinde kararan ekranı açacak parola olmayabilir.
func (a *account) pausable() bool { return a.kid || a.shared || a.limited() }

func (e *Engine) setPaused(a *account, on bool) error {
	if a.paused == on {
		return nil
	}
	if err := e.s.savePaused(a.sid, on); err != nil {
		return err
	}
	a.paused = on
	return nil
}

// Give kurala minutes (15, 30 ya da 60) ekler. rule 0 ise bilgisayarın günlük sınırına ve şu an
// kapalıysa kullanım saatine; ikisi de yoksa ErrUnknown. Bekleyen istek düşer.
func (e *Engine) Give(sid string, rule int64, minutes int) error {
	if minutes == 0 || !slices.Contains(extraMinutes, minutes) {
		return ErrInvalid
	}
	e.mu.Lock()
	err := func() error {
		a := e.accounts[sid]
		if a == nil {
			return ErrUnknown
		}
		wall := e.o.Now().Round(0)
		e.roll(a, wall)
		found, given, app := false, time.Duration(0), ""
		for i := range a.rules {
			r := &a.rules[i]
			if rule != 0 && r.ID != rule || rule == 0 && !(r.whole() && (!r.hours() || e.judge(a, *r, wall).Over)) {
				continue
			}
			found = true
			next := *r
			d := e.grant(a, &next, wall, time.Duration(minutes)*time.Minute)
			if _, err := e.s.saveRule(a, next); err != nil {
				return err
			}
			*r = next
			a.reply = &Notice{Kind: NoticeGranted, App: r.App.Name, Hours: r.hours(), Left: d}
			e.settle(a, r.ID)
			given, app = max(given, d), r.App.Name
		}
		if !found {
			return ErrUnknown
		}
		e.logExtra(a, app, given) // iki kurala verilen süre bir kez sayılır
		return nil
	}()
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

// settle elle süre verilen kuralın bekleyen isteğini düşürür ve uyarılarını baştan başlatır.
func (e *Engine) settle(a *account, rule int64) {
	if q := a.asks[rule]; q.State == AskPending {
		if err := e.s.dropAsk(q.ID); err != nil {
			e.o.Log.Warn("istek silinemedi", "err", err)
		}
		delete(a.asks, rule)
		e.gone = append(e.gone, q.ID)
	}
	delete(a.warned, rule)
	delete(a.told, rule)
}

// Prove ebeveyn parolasını, konmamışsa account Windows yöneticisinin parolasını doğrular. Yetki
// oturumu açmaz; tek bir işlemin kanıtıdır.
func (e *Engine) Prove(key, account, password string) error {
	if password == "" {
		return authz.ErrPasswordRequired
	}
	if e.ParentSet() {
		return e.try(key, func() error { return e.CheckParent(password) })
	}
	_, err := e.windows(key, account, password)
	return err
}

// QuickKey kumandanın kayıtlı onay anahtarıdır (SPKI); yoksa nil.
func (e *Engine) QuickKey(client string) ([]byte, error) {
	var key []byte
	err := e.s.db.QueryRow(`SELECT key FROM balance_quick WHERE client = ?`, client).Scan(&key)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	return key, err
}

// SetQuickKey anahtarı değiştirir; boş key siler.
func (e *Engine) SetQuickKey(client string, key []byte) error {
	if len(key) == 0 {
		_, err := e.s.db.Exec(`DELETE FROM balance_quick WHERE client = ?`, client)
		return err
	}
	_, err := e.s.db.Exec(`INSERT INTO balance_quick (client, key) VALUES (?, ?)
		ON CONFLICT (client) DO UPDATE SET key = excluded.key`, client, key)
	return err
}

func (s store) savePaused(sid string, on bool) error {
	_, err := s.db.Exec(`UPDATE balance_accounts SET paused = ? WHERE sid = ?`, on, sid)
	return err
}
