package balance

import (
	"database/sql"
	"errors"
	"time"
)

// Koruma (5.6.6, ADR-0075): hizmetin kapalı kaldığı süre, sonradan açılan hesaplar ve sınırın
// aşılabileceği açık kapılar.

const (
	beatEvery = time.Minute
	// offFloor'dan kısa kapanma (güncelleme, Windows'un açılışı) bildirilmez.
	offFloor = 3 * time.Minute
	// bootSlack: açılış anları bu kadar yakınsa bilgisayar yeniden başlamamıştır.
	bootSlack = 5 * time.Minute
)

// Açık kapılar.
const (
	DoorAdmin     = "admin"     // sınırlı hesap Windows yöneticisi, ortak da değil
	DoorUAC       = "uac"       // Windows'un yönetici izni şifre sormuyor
	DoorUnlimited = "unlimited" // sınırı olmayan standart hesap
)

// Door, sınırın aşılabileceği bir yoldur.
type Door struct {
	Kind    string
	Account string
}

// beat, servisin son çalıştığı andır.
type beat struct {
	wall      time.Time
	up, awake time.Duration
}

// offSince servis çalışmazken bilgisayarın açık (uyanık) kaldığı süredir.
func offSince(last, now beat) time.Duration {
	boot := now.wall.Add(-now.up).Sub(last.wall.Add(-last.up)).Abs()
	if now.up >= last.up && now.awake >= last.awake && boot <= bootSlack {
		return now.awake - last.awake
	}
	return now.awake // yeniden başladı: açılıştan beri
}

// guard ilk adımda kapalı kalınan süreyi bulur; sonra dakikada bir çalıştığını ve yeni hesapları
// yazar. Yalnız tick çağırır.
func (e *Engine) guard(now beat, first bool) {
	if !first && now.awake-e.lastBeat < beatEvery {
		return
	}
	e.lastBeat = now.awake
	limits := e.AnyLimits()
	if first {
		last, err := e.s.lastBeat()
		if err != nil {
			e.o.Log.Warn("son çalışma okunamadı", "err", err)
		} else if off := offSince(last, now); !last.wall.IsZero() && limits && off >= offFloor {
			if err := e.s.addOff(now.wall, off); err != nil {
				e.o.Log.Warn("kapalı süre yazılamadı", "err", err)
			}
			e.event(Event{Kind: EventOff, Off: off.Round(time.Minute)})
		}
	}
	if err := e.s.saveBeat(now); err != nil {
		e.o.Log.Warn("çalışma zamanı yazılamadı", "err", err)
	}
	list, err := e.o.Accounts()
	if err != nil {
		return
	}
	known, err := e.s.knownAccounts()
	if err != nil {
		e.o.Log.Warn("bilinen hesaplar okunamadı", "err", err)
		return
	}
	for _, x := range list {
		if known[x.SID] {
			continue
		}
		if err := e.s.addKnown(x.SID); err != nil {
			e.o.Log.Warn("hesap yazılamadı", "err", err)
		} else if limits && len(known) > 0 && !e.Limited(x.SID) {
			e.event(Event{Kind: EventNewAccount, Account: x.Name})
		}
	}
}

// Doors açık kapılardır; hiçbir hesapta sınır yoksa boştur.
func (e *Engine) Doors() ([]Door, error) {
	list, err := e.o.Accounts()
	if err != nil {
		return nil, err
	}
	if !e.AnyLimits() {
		return nil, nil
	}
	var out []Door
	admin := false
	for _, x := range list {
		switch limited := e.Limited(x.SID); {
		case !limited && !x.Admin:
			out = append(out, Door{DoorUnlimited, x.Name})
		case limited && x.Admin:
			admin = true
			if !e.Shared(x.SID) {
				out = append(out, Door{DoorAdmin, x.Name})
			}
		}
	}
	if admin && e.o.AsksPassword != nil && !e.o.AsksPassword() {
		out = append(out, Door{Kind: DoorUAC})
	}
	return out, nil
}

func (s store) lastBeat() (b beat, err error) {
	var wall, up, awake int64
	err = s.db.QueryRow(`SELECT wall, up, awake FROM balance_alive WHERE id = 1`).Scan(&wall, &up, &awake)
	if errors.Is(err, sql.ErrNoRows) {
		return b, nil
	}
	return beat{time.UnixMilli(wall), time.Duration(up) * time.Millisecond, time.Duration(awake) * time.Millisecond}, err
}

func (s store) saveBeat(b beat) error {
	_, err := s.db.Exec(`INSERT INTO balance_alive (id, wall, up, awake) VALUES (1, ?, ?, ?)
		ON CONFLICT (id) DO UPDATE SET wall = excluded.wall, up = excluded.up, awake = excluded.awake`,
		b.wall.UnixMilli(), b.up.Milliseconds(), b.awake.Milliseconds())
	return err
}

// addOff kapalı kalınan süreyi yazar; keepDays'ten eskisi silinir.
func (s store) addOff(at time.Time, off time.Duration) error {
	if _, err := s.db.Exec(`DELETE FROM balance_off WHERE at < ?`, at.AddDate(0, 0, -keepDays).UnixMilli()); err != nil {
		return err
	}
	_, err := s.db.Exec(`INSERT INTO balance_off (at, ms) VALUES (?, ?)`, at.UnixMilli(), off.Milliseconds())
	return err
}

func (s store) knownAccounts() (map[string]bool, error) {
	rows, err := s.db.Query(`SELECT sid FROM balance_known`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]bool{}
	for rows.Next() {
		var sid string
		if err := rows.Scan(&sid); err != nil {
			return nil, err
		}
		out[sid] = true
	}
	return out, rows.Err()
}

func (s store) addKnown(sid string) error {
	_, err := s.db.Exec(`INSERT OR IGNORE INTO balance_known (sid) VALUES (?)`, sid)
	return err
}
