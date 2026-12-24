package balance

import (
	"database/sql"
	"errors"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

// keepDays, kullanım kayıtlarının saklandığı gündür.
const keepDays = 90

// app boşsa kayıt bilgisayarın tamamınadır.
var schema = []string{
	`CREATE TABLE balance_accounts (
		sid TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		zone TEXT NOT NULL DEFAULT '',
		day TEXT NOT NULL DEFAULT ''
	);
	CREATE TABLE balance_rules (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		minutes INTEGER NOT NULL,
		action TEXT NOT NULL,
		skip_day TEXT NOT NULL DEFAULT '',
		UNIQUE (sid, app)
	);
	CREATE TABLE balance_usage (
		sid TEXT NOT NULL,
		day TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		ms INTEGER NOT NULL,
		PRIMARY KEY (sid, day, app)
	) WITHOUT ROWID`,
}

// account, bir Windows hesabının bellekteki durumudur.
type account struct {
	sid, name string
	zone      string // sınır konurken saklanan saat dilimi; sınır yoksa bilgisayarınki
	day       string // sayılan gün; sınır varken geri gitmez
	used      time.Duration
	pending   time.Duration // diske yazılmamış kısmı
	rules     []Rule

	ahead  bool             // saat geri alınmış: sayılan gün takvimden ileride
	warned map[int64]string // ilk uyarının verildiği gün
	told   map[int64]string // dolduğu günlüğe yazılan gün
}

func (a *account) rule(id int64) *Rule {
	for i := range a.rules {
		if a.rules[i].ID == id {
			return &a.rules[i]
		}
	}
	return nil
}

type store struct{ db *db.DB }

func openStore(d *db.DB) (store, error) { return store{d}, d.Migrate("balance", schema...) }

func (s store) load() (map[string]*account, error) {
	out := map[string]*account{}
	rows, err := s.db.Query(`SELECT a.sid, a.name, a.zone, a.day, COALESCE(u.ms, 0) FROM balance_accounts a
		LEFT JOIN balance_usage u ON u.sid = a.sid AND u.day = a.day AND u.app = ''`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		a := newAccount("", "")
		var ms int64
		if err := rows.Scan(&a.sid, &a.name, &a.zone, &a.day, &ms); err != nil {
			return nil, err
		}
		a.used = time.Duration(ms) * time.Millisecond
		out[a.sid] = a
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	rules, err := s.db.Query(`SELECT sid, id, minutes, action, skip_day FROM balance_rules WHERE app = '' ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rules.Close()
	for rules.Next() {
		var sid string
		var r Rule
		if err := rules.Scan(&sid, &r.ID, &r.Minutes, &r.Action, &r.SkipDay); err != nil {
			return nil, err
		}
		if a := out[sid]; a != nil {
			a.rules = append(a.rules, r)
		}
	}
	return out, rules.Err()
}

func newAccount(sid, name string) *account {
	return &account{sid: sid, name: name, warned: map[int64]string{}, told: map[int64]string{}}
}

func (s store) usage(sid, day string) (time.Duration, error) {
	var ms int64
	err := s.db.QueryRow(`SELECT ms FROM balance_usage WHERE sid = ? AND day = ? AND app = ''`, sid, day).Scan(&ms)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return time.Duration(ms) * time.Millisecond, err
}

const upsertAccount = `INSERT INTO balance_accounts (sid, name, zone, day) VALUES (?, ?, ?, ?)
	ON CONFLICT (sid) DO UPDATE SET name = excluded.name, zone = excluded.zone, day = excluded.day`

func (s store) saveAccount(a *account) error {
	_, err := s.db.Exec(upsertAccount, a.sid, a.name, a.zone, a.day)
	return err
}

// flush sayılan süreyi yazar. Toplam yazılır, fark değil: yineleme süreyi iki kez eklemez.
func (s store) flush(a *account) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(upsertAccount, a.sid, a.name, a.zone, a.day); err != nil {
		return err
	}
	if _, err := tx.Exec(`INSERT INTO balance_usage (sid, day, app, ms) VALUES (?, ?, '', ?)
		ON CONFLICT (sid, day, app) DO UPDATE SET ms = excluded.ms`, a.sid, a.day, a.used.Milliseconds()); err != nil {
		return err
	}
	return tx.Commit()
}

// purge hesabın son keepDays gününü bırakır. Takvime bakmaz: yanlış ileri alınmış saat geçmişi silmesin.
func (s store) purge(sid string) error {
	_, err := s.db.Exec(`DELETE FROM balance_usage WHERE sid = ?1 AND day NOT IN
		(SELECT DISTINCT day FROM balance_usage WHERE sid = ?1 ORDER BY day DESC LIMIT ?2)`, sid, keepDays)
	return err
}

// dropAfter bugüne eklenmiş ileri günleri siler.
func (s store) dropAfter(sid, day string) error {
	_, err := s.db.Exec(`DELETE FROM balance_usage WHERE sid = ? AND day > ?`, sid, day)
	return err
}

// saveRule kuralı hesapla birlikte yazar ve numarasını döner.
func (s store) saveRule(a *account, r Rule) (int64, error) {
	tx, err := s.db.Begin()
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(upsertAccount, a.sid, a.name, a.zone, a.day); err != nil {
		return 0, err
	}
	var id int64
	if err := tx.QueryRow(`INSERT INTO balance_rules (sid, app, minutes, action, skip_day) VALUES (?, '', ?, ?, ?)
		ON CONFLICT (sid, app) DO UPDATE SET minutes = excluded.minutes, action = excluded.action, skip_day = excluded.skip_day
		RETURNING id`, a.sid, r.Minutes, r.Action, r.SkipDay).Scan(&id); err != nil {
		return 0, err
	}
	return id, tx.Commit()
}

func (s store) removeRule(id int64) error {
	_, err := s.db.Exec(`DELETE FROM balance_rules WHERE id = ?`, id)
	return err
}
