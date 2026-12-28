package parent

import (
	"database/sql"
	"errors"
	"fmt"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

// Taşıma (ADR-0099): 6.4.3'e kadar bu veritabanında duran süreler, kurallar ve profiller Dijital
// denge motoruna bir kez verilir. Buradaki kopya silinmez; 6.4.3'e dönülürse taşındığı günkü hâliyle
// durur.

// exported taşınan tablolar ve satırların sırasıdır. Ebeveyn parolası ve onay anahtarları taşınmaz.
var exported = []struct{ name, order string }{
	{"balance_accounts", "rowid"}, {"balance_rules", "id"}, {"balance_usage", "sid, day, app"}, {"balance_apps", "app"},
	{"balance_asks", "id"}, {"balance_exempt", "rowid"}, {"balance_holidays", "first"}, {"balance_alive", "id"},
	{"balance_off", "rowid"}, {"balance_known", "sid"}, {"balance_gate", "sid, app"}, {"balance_known_apps", "sid, app"},
	{"balance_app_asks", "id"}, {"balance_categories", "app"}, {"balance_extra", "sid, day, app"}, {"balance_tasks", "id"},
}

// Table bir tablonun satırlarıdır; değerler tam sayı ya da metindir.
type Table struct {
	Columns []string `json:"columns"`
	Rows    [][]any  `json:"rows"`
}

// Data taşınan veridir.
type Data struct {
	Tables    map[string]Table `json:"tables"`
	Sequences map[string]int64 `json:"sequences"`
}

// Export eski veriyi tek anın görüntüsü olarak okur.
func Export(d *db.DB) (Data, error) {
	out := Data{Tables: map[string]Table{}, Sequences: map[string]int64{}}
	tx, err := d.Begin()
	if err != nil {
		return out, err
	}
	defer tx.Rollback()
	for _, t := range exported {
		table, err := readTable(tx, t.name, t.order)
		if err != nil {
			return out, fmt.Errorf("%s: %w", t.name, err)
		}
		if len(table.Rows) > 0 {
			out.Tables[t.name] = table
		}
		var seq int64
		err = tx.QueryRow(`SELECT seq FROM sqlite_sequence WHERE name = ?`, t.name).Scan(&seq)
		if err == nil {
			out.Sequences[t.name] = seq
		} else if !errors.Is(err, sql.ErrNoRows) {
			return out, err
		}
	}
	return out, nil
}

func readTable(tx *sql.Tx, name, order string) (t Table, err error) {
	rows, err := tx.Query(`SELECT * FROM ` + name + ` ORDER BY ` + order)
	if err != nil {
		return t, err
	}
	defer rows.Close()
	if t.Columns, err = rows.Columns(); err != nil {
		return t, err
	}
	for rows.Next() {
		row, to := make([]any, len(t.Columns)), make([]any, len(t.Columns))
		for i := range row {
			to[i] = &row[i]
		}
		if err := rows.Scan(to...); err != nil {
			return t, err
		}
		for i, v := range row {
			switch v := v.(type) {
			case int64, string:
			case []byte:
				row[i] = string(v)
			default:
				return t, fmt.Errorf("%s sütununda beklenmeyen değer (%T)", t.Columns[i], v)
			}
		}
		t.Rows = append(t.Rows, row)
	}
	return t, rows.Err()
}

// movedSchema ayrı modüldür: "balance" modülünün sürümü artsaydı 6.4.3 veritabanını açamazdı.
const movedSchema = `CREATE TABLE balance_moved (id INTEGER PRIMARY KEY CHECK (id = 1), at INTEGER NOT NULL)`

// Moved: eski veri motora taşındı.
func Moved(d *db.DB) (bool, error) {
	if err := d.Migrate("digitalbalance", movedSchema); err != nil {
		return false, err
	}
	var n int
	err := d.QueryRow(`SELECT COUNT(*) FROM balance_moved`).Scan(&n)
	return n > 0, err
}

// SetMoved taşımanın bittiğini yazar.
func SetMoved(d *db.DB) error {
	if _, err := Moved(d); err != nil {
		return err
	}
	_, err := d.Exec(`INSERT INTO balance_moved (id, at) VALUES (1, ?) ON CONFLICT (id) DO NOTHING`, time.Now().UnixMilli())
	return err
}

// OldAccount taşınmamış verideki hesaptır; motor kurulana dek Yönetici Modu'nun koruması buna bakar.
type OldAccount struct {
	SID, Name            string
	Kid, Limited, Shared bool
	Rules                bool // kendi sınırı var (profilinki sayılmaz)
}

// OldAccounts taşınmamış verideki hesaplardır.
func OldAccounts(d *db.DB) ([]OldAccount, error) {
	rows, err := d.Query(`SELECT sid, name, kid, shared,
		EXISTS (SELECT 1 FROM balance_rules r WHERE r.sid = a.sid)
			OR EXISTS (SELECT 1 FROM balance_gate g WHERE g.sid = a.sid AND g.rule = 'block')
			OR gate <> 'open' OR homework NOT IN ('', '[]', 'null') OR breaks LIKE '%"force":true%',
		profile FROM balance_accounts a ORDER BY rowid`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []OldAccount
	for rows.Next() {
		var a OldAccount
		var profile string
		if err := rows.Scan(&a.SID, &a.Name, &a.Kid, &a.Shared, &a.Rules, &profile); err != nil {
			return nil, err
		}
		a.Limited = a.Rules || profile != ""
		out = append(out, a)
	}
	return out, rows.Err()
}
