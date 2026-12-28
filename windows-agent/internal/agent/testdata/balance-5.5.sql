-- 5.5 sürümünün şemasıyla deneme verisi (sahte hesap)
BEGIN TRANSACTION;
CREATE TABLE balance_accounts (
		sid TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		zone TEXT NOT NULL DEFAULT '',
		day TEXT NOT NULL DEFAULT ''
	);
INSERT INTO "balance_accounts" VALUES('S-1-5-21-0-1001','TEST\cocuk','TR','2027-01-10');
CREATE TABLE balance_apps (
		app TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		keys TEXT NOT NULL
	) WITHOUT ROWID;
CREATE TABLE balance_asks (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		rule INTEGER NOT NULL,
		day TEXT NOT NULL,
		at INTEGER NOT NULL,
		state TEXT NOT NULL,
		minutes INTEGER NOT NULL DEFAULT 0
	);
CREATE TABLE balance_exempt (
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		PRIMARY KEY (sid, app)
	);
CREATE TABLE balance_rules (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		minutes INTEGER NOT NULL,
		action TEXT NOT NULL,
		skip_day TEXT NOT NULL DEFAULT '', app_name TEXT NOT NULL DEFAULT '', app_keys TEXT NOT NULL DEFAULT '', extra_day TEXT NOT NULL DEFAULT '', extra_ms INTEGER NOT NULL DEFAULT 0, hours TEXT NOT NULL DEFAULT '', until_ms INTEGER NOT NULL DEFAULT 0, off_days INTEGER NOT NULL DEFAULT 0,
		UNIQUE (sid, app)
	);
INSERT INTO "balance_rules" VALUES(1,'S-1-5-21-0-1001','',90,'lock','','','','',0,'',0,0);
INSERT INTO "balance_rules" VALUES(2,'S-1-5-21-0-1001','@hours',0,'dim','','','','',0,'[{"days":127,"from":540,"to":1260}]',0,0);
CREATE TABLE balance_usage (
		sid TEXT NOT NULL,
		day TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		ms INTEGER NOT NULL,
		PRIMARY KEY (sid, day, app)
	) WITHOUT ROWID;
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2027-01-10','',1800000);
INSERT INTO "schema_versions" VALUES('balance',4);
DELETE FROM "sqlite_sequence";
INSERT INTO "sqlite_sequence" VALUES('balance_rules',2);
COMMIT;
