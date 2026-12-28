-- 6.4.3'ün kendi koduyla üretilmiş deneme veritabanı (sahte hesaplar). Ebeveyn parolası: anne-parolası
BEGIN TRANSACTION;
CREATE TABLE balance_accounts (
		sid TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		zone TEXT NOT NULL DEFAULT '',
		day TEXT NOT NULL DEFAULT ''
	, shared INTEGER NOT NULL DEFAULT 0, child INTEGER NOT NULL DEFAULT 0, kid INTEGER NOT NULL DEFAULT 0, age TEXT NOT NULL DEFAULT '', profile TEXT NOT NULL DEFAULT '', paused INTEGER NOT NULL DEFAULT 0, gate TEXT NOT NULL DEFAULT 'open', homework TEXT NOT NULL DEFAULT '', homework_skip TEXT NOT NULL DEFAULT '', breaks TEXT NOT NULL DEFAULT '');
INSERT INTO "balance_accounts" VALUES('S-1-5-21-0-1001','TEST\cocuk','UTC','2026-12-28',0,0,0,'','',0,'approve','[{"days":3,"from":1020,"to":1110}]','','{"eyes":true,"every":45,"length":10}');
INSERT INTO "balance_accounts" VALUES('S-1-5-21-0-1002','TEST\yonetici','','2026-12-28',1,1,0,'','child:1',0,'open','','','');
INSERT INTO "balance_accounts" VALUES('child:1','Ayşe Çağla','UTC','2026-12-28',0,0,1,'8-12','',0,'open','','','');
CREATE TABLE balance_alive (id INTEGER PRIMARY KEY, wall INTEGER NOT NULL, up INTEGER NOT NULL, awake INTEGER NOT NULL);
INSERT INTO "balance_alive" VALUES(1,1798452905105,3600221,3600221);
CREATE TABLE balance_app_asks (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		at INTEGER NOT NULL
	);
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
INSERT INTO "balance_asks" VALUES(1,'S-1-5-21-0-1001',1,'2026-12-28',1798452911106,'pending',0);
CREATE TABLE balance_categories (app TEXT PRIMARY KEY, name TEXT NOT NULL, keys TEXT NOT NULL, category TEXT NOT NULL) WITHOUT ROWID;
INSERT INTO "balance_categories" VALUES('start:oyun','Listedeki start:oyun','["start:oyun"]','game');
CREATE TABLE balance_exempt (
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		PRIMARY KEY (sid, app)
	);
INSERT INTO "balance_exempt" VALUES('S-1-5-21-0-1001','start:ders','Listedeki start:ders','["start:ders"]');
CREATE TABLE balance_extra (sid TEXT NOT NULL, day TEXT NOT NULL, app TEXT NOT NULL, ms INTEGER NOT NULL, PRIMARY KEY (sid, day, app)) WITHOUT ROWID;
INSERT INTO "balance_extra" VALUES('S-1-5-21-0-1001','2026-12-28','',900000);
CREATE TABLE balance_gate (
		sid TEXT NOT NULL,
		app TEXT NOT NULL,
		name TEXT NOT NULL,
		keys TEXT NOT NULL,
		rule TEXT NOT NULL,
		PRIMARY KEY (sid, app)
	) WITHOUT ROWID;
INSERT INTO "balance_gate" VALUES('S-1-5-21-0-1001','start:yasak','Listedeki start:yasak','["start:yasak"]','block');
CREATE TABLE balance_holidays (
		first TEXT PRIMARY KEY,
		last TEXT NOT NULL
	) WITHOUT ROWID;
INSERT INTO "balance_holidays" VALUES('2027-01-22','2027-02-05');
CREATE TABLE balance_known (sid TEXT PRIMARY KEY) WITHOUT ROWID;
INSERT INTO "balance_known" VALUES('S-1-5-21-0-1001');
INSERT INTO "balance_known" VALUES('S-1-5-21-0-1002');
CREATE TABLE balance_known_apps (sid TEXT NOT NULL, app TEXT NOT NULL, PRIMARY KEY (sid, app)) WITHOUT ROWID;
INSERT INTO "balance_known_apps" VALUES('S-1-5-21-0-1001','start:eski');
CREATE TABLE balance_off (at INTEGER NOT NULL, ms INTEGER NOT NULL);
CREATE TABLE balance_parent (
		id INTEGER PRIMARY KEY CHECK (id = 1),
		opener TEXT NOT NULL,
		salt BLOB,
		hash BLOB,
		rounds INTEGER NOT NULL DEFAULT 0,
		reset_remote INTEGER NOT NULL DEFAULT 0
	);
INSERT INTO "balance_parent" VALUES(1,'S-1-5-21-0-1002',X'55B07EFD5AC82777BDC7A9CBDDDC87E6',X'EAAB25AB8982DA30361CE0E0D55692D8502FCFB30A39BA59E582E2A291443A5F',600000,0);
CREATE TABLE balance_quick (client TEXT PRIMARY KEY, key BLOB NOT NULL) WITHOUT ROWID;
INSERT INTO "balance_quick" VALUES('c:telefon',X'3059301306072A8648CE3D020106082A8648CE3D030107034200046B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C2964FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5');
CREATE TABLE balance_rules (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		minutes INTEGER NOT NULL,
		action TEXT NOT NULL,
		skip_day TEXT NOT NULL DEFAULT '', app_name TEXT NOT NULL DEFAULT '', app_keys TEXT NOT NULL DEFAULT '', extra_day TEXT NOT NULL DEFAULT '', extra_ms INTEGER NOT NULL DEFAULT 0, hours TEXT NOT NULL DEFAULT '', until_ms INTEGER NOT NULL DEFAULT 0, off_days INTEGER NOT NULL DEFAULT 0, day_minutes TEXT NOT NULL DEFAULT '',
		UNIQUE (sid, app)
	);
INSERT INTO "balance_rules" VALUES(1,'S-1-5-21-0-1001','',90,'lock','','','','2026-12-28',900000,'',0,64,'[60,60,60,60,60,120,0]');
INSERT INTO "balance_rules" VALUES(2,'S-1-5-21-0-1001','start:oyun',30,'warn','','Listedeki start:oyun','["start:oyun"]','',0,'',0,0,'');
INSERT INTO "balance_rules" VALUES(3,'S-1-5-21-0-1001','cat:game',45,'dim','','Oyunlar','["cat:game"]','',0,'',0,0,'');
INSERT INTO "balance_rules" VALUES(5,'S-1-5-21-0-1001','@hours',0,'dim','','','','',0,'[{"days":127,"from":0,"to":1439}]',0,0,'');
INSERT INTO "balance_rules" VALUES(6,'child:1','',75,'dim','','','','',0,'',0,0,'');
CREATE TABLE balance_tasks (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		sid TEXT NOT NULL,
		name TEXT NOT NULL,
		minutes INTEGER NOT NULL,
		daily INTEGER NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		state TEXT NOT NULL DEFAULT '',
		day TEXT NOT NULL DEFAULT ''
	);
INSERT INTO "balance_tasks" VALUES(2000000001,'S-1-5-21-0-1001','Kitap oku',20,1,'','','');
CREATE TABLE balance_usage (
		sid TEXT NOT NULL,
		day TEXT NOT NULL,
		app TEXT NOT NULL DEFAULT '',
		ms INTEGER NOT NULL,
		PRIMARY KEY (sid, day, app)
	) WITHOUT ROWID;
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-09','',11400000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-09','start:oyun',5700000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-10','',10800000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-10','start:oyun',5400000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-11','',10200000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-11','start:oyun',5100000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-12','',9600000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-12','start:oyun',4800000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-13','',9000000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-13','start:oyun',4500000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-14','',8400000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-14','start:oyun',4200000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-15','',7800000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-15','start:oyun',3900000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-16','',7200000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-16','start:oyun',3600000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-17','',6600000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-17','start:oyun',3300000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-18','',6000000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-18','start:oyun',3000000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-19','',5400000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-19','start:oyun',2700000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-20','',4800000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-20','start:oyun',2400000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-21','',4200000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-21','start:oyun',2100000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-22','',3600000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-22','start:oyun',1800000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-23','',3000000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-23','start:oyun',1500000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-24','',2400000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-24','start:oyun',1200000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-25','',1800000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-25','start:oyun',900000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-26','',1200000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-26','start:oyun',600000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-27','',600000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-27','start:oyun',300000);
INSERT INTO "balance_usage" VALUES('S-1-5-21-0-1001','2026-12-28','',0);
INSERT INTO "schema_versions" VALUES('balance',17);
DELETE FROM "sqlite_sequence";
INSERT INTO "sqlite_sequence" VALUES('balance_app_asks',1000000000);
INSERT INTO "sqlite_sequence" VALUES('balance_tasks',2000000001);
INSERT INTO "sqlite_sequence" VALUES('balance_rules',7);
INSERT INTO "sqlite_sequence" VALUES('balance_asks',1);
COMMIT;
