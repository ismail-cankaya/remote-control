package balance

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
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
	// app: sürenin yazıldığı ad; keys: uygulamanın bütün adları (JSON).
	`CREATE TABLE balance_apps (
		app TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		keys TEXT NOT NULL
	) WITHOUT ROWID;
	ALTER TABLE balance_rules ADD COLUMN app_name TEXT NOT NULL DEFAULT '';
	ALTER TABLE balance_rules ADD COLUMN app_keys TEXT NOT NULL DEFAULT '';`,
	// Ek süre: verilen süre kuralda, istek ayrı tablodadır (yalnız sayılan günün istekleri durur).
	`ALTER TABLE balance_rules ADD COLUMN extra_day TEXT NOT NULL DEFAULT '';
	ALTER TABLE balance_rules ADD COLUMN extra_ms INTEGER NOT NULL DEFAULT 0;
	CREATE TABLE balance_asks (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		rule INTEGER NOT NULL,
		day TEXT NOT NULL,
		at INTEGER NOT NULL,
		state TEXT NOT NULL,
		minutes INTEGER NOT NULL DEFAULT 0
	);`,
	// Kullanım saatleri (app = '@hours'), uygulanmayan günler ve sınıra sayılmayan uygulamalar.
	`ALTER TABLE balance_rules ADD COLUMN hours TEXT NOT NULL DEFAULT '';
	ALTER TABLE balance_rules ADD COLUMN until_ms INTEGER NOT NULL DEFAULT 0;
	ALTER TABLE balance_rules ADD COLUMN off_days INTEGER NOT NULL DEFAULT 0;
	CREATE TABLE balance_exempt (
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		PRIMARY KEY (sid, app)
	);`,
	// Ortak hesap ve ebeveyn parolasının özeti (ADR-0070); opener: parolayı koymadan ekranı açan
	// Windows yönetici hesabının SID'i.
	`ALTER TABLE balance_accounts ADD COLUMN shared INTEGER NOT NULL DEFAULT 0;
	CREATE TABLE balance_parent (
		id INTEGER PRIMARY KEY CHECK (id = 1),
		opener TEXT NOT NULL,
		salt BLOB,
		hash BLOB,
		rounds INTEGER NOT NULL DEFAULT 0,
		reset_remote INTEGER NOT NULL DEFAULT 0
	);`,
	// Süre yalnız çocuk kullanırken işlesin (ChildMode, ADR-0071).
	`ALTER TABLE balance_accounts ADD COLUMN child INTEGER NOT NULL DEFAULT 0;`,
	// Günlerin kendi süresi (JSON, 7 sayı) ve tatiller (ADR-0072).
	`ALTER TABLE balance_rules ADD COLUMN day_minutes TEXT NOT NULL DEFAULT '';
	CREATE TABLE balance_holidays (
		first TEXT PRIMARY KEY,
		last TEXT NOT NULL
	) WITHOUT ROWID;`,
	// Çocuk profili (kid, sid'i "child:<n>") ve Windows hesabının bağlı olduğu profil (ADR-0073).
	`ALTER TABLE balance_accounts ADD COLUMN kid INTEGER NOT NULL DEFAULT 0;
	ALTER TABLE balance_accounts ADD COLUMN age TEXT NOT NULL DEFAULT '';
	ALTER TABLE balance_accounts ADD COLUMN profile TEXT NOT NULL DEFAULT '';`,
	// Koruma (ADR-0075): servisin son çalıştığı an, kapalı kaldığı süreler ve bilinen hesaplar.
	`CREATE TABLE balance_alive (id INTEGER PRIMARY KEY, wall INTEGER NOT NULL, up INTEGER NOT NULL, awake INTEGER NOT NULL);
	CREATE TABLE balance_off (at INTEGER NOT NULL, ms INTEGER NOT NULL);
	CREATE TABLE balance_known (sid TEXT PRIMARY KEY) WITHOUT ROWID;`,
	// Hızlı işlemler (ADR-0076): ara verilen hesap ve kumandaların onay anahtarı (SPKI).
	`ALTER TABLE balance_accounts ADD COLUMN paused INTEGER NOT NULL DEFAULT 0;
	CREATE TABLE balance_quick (client TEXT PRIMARY KEY, key BLOB NOT NULL) WITHOUT ROWID;`,
	// İzinli ve engelli uygulamalar (ADR-0077).
	`ALTER TABLE balance_accounts ADD COLUMN gate TEXT NOT NULL DEFAULT 'open';
	CREATE TABLE balance_gate (
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		rule TEXT NOT NULL,
		PRIMARY KEY (sid, app)
	) WITHOUT ROWID;`,
	// Yeni uygulama onayı (ADR-0078): bilinen uygulama adları ve bekleyen izin istekleri.
	fmt.Sprintf(`CREATE TABLE balance_known_apps (sid TEXT NOT NULL, app TEXT NOT NULL, PRIMARY KEY (sid, app)) WITHOUT ROWID;
	CREATE TABLE balance_app_asks (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		at INTEGER NOT NULL
	);
	INSERT INTO sqlite_sequence (name, seq) VALUES ('balance_app_asks', %d);`, firstWant),
	// Kategorisi elle seçilen uygulamalar (ADR-0079).
	`CREATE TABLE balance_categories (app TEXT PRIMARY KEY, name TEXT NOT NULL, keys TEXT NOT NULL, category TEXT NOT NULL) WITHOUT ROWID;`,
	// Ödev saati (ADR-0080): saatler (JSON) ve uygulanmayan gün.
	`ALTER TABLE balance_accounts ADD COLUMN homework TEXT NOT NULL DEFAULT '';
	ALTER TABLE balance_accounts ADD COLUMN homework_skip TEXT NOT NULL DEFAULT '';`,
	// Verilen ek süreler, haftalık özet için (ADR-0081).
	`CREATE TABLE balance_extra (sid TEXT NOT NULL, day TEXT NOT NULL, app TEXT NOT NULL, ms INTEGER NOT NULL, PRIMARY KEY (sid, day, app)) WITHOUT ROWID;`,
	// Mola ayarı (ADR-0082), JSON.
	`ALTER TABLE balance_accounts ADD COLUMN breaks TEXT NOT NULL DEFAULT '';`,
	// Görevler (ADR-0083).
	fmt.Sprintf(`CREATE TABLE balance_tasks (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		name TEXT NOT NULL,
		minutes INTEGER NOT NULL,
		daily INTEGER NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		state TEXT NOT NULL DEFAULT '',
		day TEXT NOT NULL DEFAULT ''
	);
	INSERT INTO sqlite_sequence (name, seq) VALUES ('balance_tasks', %d);`, firstTask),
}

// account, bir Windows hesabının bellekteki durumudur.
type account struct {
	sid, name string
	zone      string // sınır konurken saklanan saat dilimi; sınır yoksa bilgisayarınki
	day       string // sayılan gün; sınır varken geri gitmez
	used      time.Duration
	pending   time.Duration // diske yazılmamış kısmı
	rules     []Rule
	apps      map[string]time.Duration // uygulama başına bugünkü süre
	dirty     map[string]bool          // diske yazılmamış uygulamalar

	ahead  bool             // saat geri alınmış: sayılan gün takvimden ileride
	warned map[int64]string // ilk uyarının verildiği gün
	told   map[int64]string // dolduğu günlüğe yazılan gün
	asks   map[int64]Ask    // kuralın sayılan gündeki son isteği
	reply  *Notice          // henüz gösterilmemiş yanıt
	exempt []App            // sınıra sayılmayan uygulamalar
	shared bool             // çocuk da kullanıyor: süre dolunca ekran parolayla açılır (ADR-0070)
	child  ChildMode

	kid          bool   // çocuk profili; Windows hesabı değil
	age          string // Ages
	paused       bool   // telefondan ara verildi
	gate         string // GateOpen, GateAllow
	list         []GatedApp
	passes       map[string]pass
	known        map[string]bool // GateApprove: onay istemeyen adlar
	wants        []AppAsk
	tasks        []Task
	breaks       Breaks
	rest         rest
	homework     []Window
	homeworkSkip string // ödev saatinin uygulanmadığı gün
	profile      string // Windows hesabında: süresi işleyen (ya da son seçilen) çocuk
}

func (a *account) rule(id int64) *Rule {
	for i := range a.rules {
		if a.rules[i].ID == id {
			return &a.rules[i]
		}
	}
	return nil
}

// countApp süreyi öndeki uygulamaya yazar. Kural uygulamayı başka adından tanıdıysa süre kuralın
// adına yazılır; yoksa sınır hiç dolmazdı.
func (a *account) countApp(app *App, step time.Duration) {
	if app == nil || step == 0 {
		return
	}
	key := app.Keys[0]
	for _, r := range a.rules {
		if r.Category() == "" && r.matches(app) && !slices.Contains(r.App.Keys, key) {
			key = r.App.Keys[0]
			break
		}
	}
	a.apps[key] += step
	a.dirty[key] = true
}

type store struct{ db *db.DB }

func openStore(d *db.DB) (store, error) { return store{d}, d.Migrate("balance", schema...) }

func (s store) load() (map[string]*account, error) {
	out := map[string]*account{}
	rows, err := s.db.Query(`SELECT a.sid, a.name, a.zone, a.day, a.shared, a.child, a.kid, a.age, a.profile, a.paused, a.gate, COALESCE(u.ms, 0) FROM balance_accounts a
		LEFT JOIN balance_usage u ON u.sid = a.sid AND u.day = a.day AND u.app = ''`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		a := newAccount("", "")
		var ms int64
		if err := rows.Scan(&a.sid, &a.name, &a.zone, &a.day, &a.shared, &a.child, &a.kid, &a.age, &a.profile, &a.paused, &a.gate, &ms); err != nil {
			return nil, err
		}
		a.used = time.Duration(ms) * time.Millisecond
		out[a.sid] = a
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	for _, a := range out {
		if a.apps, err = s.appUsage(a.sid, a.day); err != nil {
			return nil, err
		}
	}
	rules, err := s.db.Query(`SELECT sid, id, app, app_name, app_keys, minutes, action, skip_day, extra_day, extra_ms, hours, until_ms, off_days, day_minutes FROM balance_rules ORDER BY id`)
	if err != nil {
		return nil, err
	}
	defer rules.Close()
	for rules.Next() {
		var sid string
		var r Rule
		var app, keys, hours, days string
		var extra, until int64
		if err := rules.Scan(&sid, &r.ID, &app, &r.App.Name, &keys, &r.Minutes, &r.Action, &r.SkipDay, &r.ExtraDay, &extra, &hours, &until, &r.OffDays, &days); err != nil {
			return nil, err
		}
		r.Extra = time.Duration(extra) * time.Millisecond
		if days != "" {
			if err := json.Unmarshal([]byte(days), &r.DayMinutes); err != nil {
				return nil, fmt.Errorf("günlerin süresi okunamadı: %w", err)
			}
		}
		if until > 0 {
			r.ExtraUntil = time.UnixMilli(until)
		}
		if app == hoursKey {
			if r.Hours, err = decodeHours(hours); err != nil {
				return nil, err
			}
		} else if app != "" {
			r.App.Keys = decodeKeys(app, keys)
		}
		if a := out[sid]; a != nil {
			a.rules = append(a.rules, r)
		}
	}
	if err := rules.Err(); err != nil {
		return nil, err
	}
	if err := errors.Join(s.loadExempt(out), s.loadGate(out), s.loadNewApps(out), s.loadHomework(out), s.loadBreaks(out), s.loadTasks(out)); err != nil {
		return nil, err
	}
	return out, s.loadAsks(out)
}

func newAccount(sid, name string) *account {
	return &account{sid: sid, name: name, gate: GateOpen, known: map[string]bool{}, warned: map[int64]string{}, told: map[int64]string{}, asks: map[int64]Ask{},
		apps: map[string]time.Duration{}, dirty: map[string]bool{}}
}

// decodeKeys: ilk ad her zaman app'tir.
func decodeKeys(app, raw string) []string {
	var keys []string
	_ = json.Unmarshal([]byte(raw), &keys)
	return append([]string{app}, slices.DeleteFunc(keys, func(k string) bool { return k == app || k == "" })...)
}

func encodeKeys(keys []string) string {
	b, _ := json.Marshal(keys)
	return string(b)
}

func (s store) appUsage(sid, day string) (map[string]time.Duration, error) {
	out := map[string]time.Duration{}
	rows, err := s.db.Query(`SELECT app, ms FROM balance_usage WHERE sid = ? AND day = ? AND app <> ''`, sid, day)
	if err != nil {
		return out, err
	}
	defer rows.Close()
	for rows.Next() {
		var app string
		var ms int64
		if err := rows.Scan(&app, &ms); err != nil {
			return out, err
		}
		out[app] = time.Duration(ms) * time.Millisecond
	}
	return out, rows.Err()
}

// loadApps görülen uygulamaların adlarını okur.
func (s store) loadApps() (map[string]App, error) {
	out := map[string]App{}
	rows, err := s.db.Query(`SELECT app, name, keys FROM balance_apps`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var app, name, keys string
		if err := rows.Scan(&app, &name, &keys); err != nil {
			return nil, err
		}
		out[app] = App{Keys: decodeKeys(app, keys), Name: name}
	}
	return out, rows.Err()
}

func (s store) saveApp(a App) error {
	_, err := s.db.Exec(`INSERT INTO balance_apps (app, name, keys) VALUES (?, ?, ?)
		ON CONFLICT (app) DO UPDATE SET name = excluded.name, keys = excluded.keys`, a.Keys[0], a.Name, encodeKeys(a.Keys))
	return err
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
	const upsert = `INSERT INTO balance_usage (sid, day, app, ms) VALUES (?, ?, ?, ?)
		ON CONFLICT (sid, day, app) DO UPDATE SET ms = excluded.ms`
	if _, err := tx.Exec(upsert, a.sid, a.day, "", a.used.Milliseconds()); err != nil {
		return err
	}
	for app := range a.dirty {
		if _, err := tx.Exec(upsert, a.sid, a.day, app, a.apps[app].Milliseconds()); err != nil {
			return err
		}
	}
	return tx.Commit()
}

// purge hesabın son keepDays gününü bırakır. Takvime bakmaz: yanlış ileri alınmış saat geçmişi silmesin.
func (s store) purge(sid string) error {
	_, err := s.db.Exec(`DELETE FROM balance_usage WHERE sid = ?1 AND day NOT IN
		(SELECT DISTINCT day FROM balance_usage WHERE sid = ?1 ORDER BY day DESC LIMIT ?2)`, sid, keepDays)
	if err == nil { // hiçbir kayıtta kalmayan uygulama adları
		_, err = s.db.Exec(`DELETE FROM balance_apps WHERE app NOT IN (SELECT app FROM balance_usage)`)
	}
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
	app, keys := "", ""
	if !r.whole() {
		app, keys = r.App.Keys[0], encodeKeys(r.App.Keys)
	}
	if r.hours() {
		app = hoursKey
	}
	var id int64
	if err := tx.QueryRow(`INSERT INTO balance_rules (sid, app, app_name, app_keys, minutes, action, skip_day, extra_day, extra_ms, hours, until_ms, off_days, day_minutes)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT (sid, app) DO UPDATE SET app_name = excluded.app_name, app_keys = excluded.app_keys, minutes = excluded.minutes, action = excluded.action, skip_day = excluded.skip_day, extra_day = excluded.extra_day, extra_ms = excluded.extra_ms, hours = excluded.hours, until_ms = excluded.until_ms, off_days = excluded.off_days, day_minutes = excluded.day_minutes
		RETURNING id`, a.sid, app, r.App.Name, keys, r.Minutes, r.Action, r.SkipDay, r.ExtraDay, r.Extra.Milliseconds(), encodeHours(r.Hours), untilMs(r), r.OffDays, encodeDays(r.DayMinutes)).Scan(&id); err != nil {
		return 0, err
	}
	return id, tx.Commit()
}

func encodeDays(d DayMinutes) string {
	if d == (DayMinutes{}) {
		return ""
	}
	b, _ := json.Marshal(d)
	return string(b)
}

func untilMs(r Rule) int64 {
	if r.ExtraUntil.IsZero() {
		return 0
	}
	return r.ExtraUntil.UnixMilli()
}

func (s store) removeRule(id int64) error {
	_, err := s.db.Exec(`DELETE FROM balance_rules WHERE id = ?`, id)
	if err == nil {
		_, err = s.db.Exec(`DELETE FROM balance_asks WHERE rule = ?`, id)
	}
	return err
}
