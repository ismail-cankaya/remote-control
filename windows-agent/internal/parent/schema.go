package parent

import "fmt"

// schema, 6.4.3'e kadar dijital dengenin bu veritabanında durduğu tablolardır (modül adı "balance").
// Süreler ve kurallar 6.5.0'da ayrı motora taşındı (export.go); burada yalnız balance_parent ve
// balance_quick kullanılır. Eski sürüme dönülebilsin diye tablolar silinmez, adımlar değiştirilmez.
//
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
	INSERT INTO sqlite_sequence (name, seq) VALUES ('balance_app_asks', %d);`, 1_000_000_000),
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
	INSERT INTO sqlite_sequence (name, seq) VALUES ('balance_tasks', %d);`, 2_000_000_000),
}
