-- 5.0 sürümünün şemasıyla deneme verisi (sahte hesap)
BEGIN TRANSACTION;
CREATE TABLE balance_accounts (
		sid TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		zone TEXT NOT NULL DEFAULT '',
		day TEXT NOT NULL DEFAULT ''
	);
INSERT INTO "balance_accounts" VALUES('S-1-5-21-0-1001','TEST\cocuk','TR','2027-01-10');
CREATE TABLE balance_rules (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		minutes INTEGER NOT NULL,
		action TEXT NOT NULL,
		skip_day TEXT NOT NULL DEFAULT '',
		UNIQUE (sid, app)
	);
INSERT INTO "balance_rules" VALUES(1,'S-1-5-21-0-1001','',60,'lock','');
CREATE TABLE balance_usage (
		sid TEXT NOT NULL,
		day TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		ms INTEGER NOT NULL,
		PRIMARY KEY (sid, day, app)
	) WITHOUT ROWID;
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2027-01-10','',1200000);
INSERT INTO "schema_versions" VALUES('balance',1);
DELETE FROM "sqlite_sequence";
INSERT INTO "sqlite_sequence" VALUES('balance_rules',1);
COMMIT;
