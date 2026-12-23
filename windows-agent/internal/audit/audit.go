// Package audit, denetim günlüğüdür (ADR-0063): kim, ne zaman, hangi işlem, sonuç. Satırlar
// özet zinciriyle bağlıdır. Parola, mesaj metni, pencere başlığı, ses ve görüntü yazılmaz.
package audit

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/binary"
	"errors"
	"fmt"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

// Sonuçlar.
const (
	ResultAllowed = "allowed" // işlem başlamadan önce yazılır
	ResultDenied  = "denied"
	ResultFailed  = "failed" // izin verilmişti, işlem başarısız oldu
)

const maxField = 200

// Entry, günlüğe yazılacak olaydır. Detail yalnız sabit, kişisel olmayan bilgi taşır.
type Entry struct {
	ClientID, ClientName string
	Action, Result       string
	Detail               string
}

// Log, denetim günlüğüdür.
type Log struct {
	db     *db.DB
	now    func() time.Time
	verify sync.Mutex // Verify ile Cleanup aynı anda çalışmaz
}

const schema1 = `CREATE TABLE audit_log (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	at INTEGER NOT NULL,
	client_id TEXT NOT NULL,
	client_name TEXT NOT NULL,
	action TEXT NOT NULL,
	result TEXT NOT NULL,
	detail TEXT NOT NULL,
	prev_hash BLOB NOT NULL,
	hash BLOB NOT NULL
);
CREATE INDEX audit_log_at ON audit_log (at);`

// Open günlüğün tablolarını hazırlar. now nil ise time.Now.
func Open(d *db.DB, now func() time.Time) (*Log, error) {
	if now == nil {
		now = time.Now
	}
	if err := d.Migrate("audit", schema1, schema2); err != nil {
		return nil, err
	}
	return &Log{db: d, now: now}, nil
}

// Write olayı zincirin sonuna ekler; hata dönerse kayıt yoktur ve işlem yapılmamalıdır.
func (l *Log) Write(ctx context.Context, e Entry) error {
	if l == nil {
		return errors.New("audit: günlük yok")
	}
	if e.Action == "" || e.Result == "" {
		return errors.New("audit: action ve result gerekli")
	}
	for _, f := range []*string{&e.ClientID, &e.ClientName, &e.Action, &e.Result, &e.Detail} {
		*f = clip(*f)
	}
	tx, err := l.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	prev := make([]byte, sha256.Size)
	var last int64
	err = tx.QueryRowContext(ctx, `SELECT id, hash FROM audit_log ORDER BY id DESC LIMIT 1`).Scan(&last, &prev)
	if errors.Is(err, sql.ErrNoRows) { // bütün satırların süresi dolduysa zincir oradan sürer
		err = tx.QueryRowContext(ctx, `SELECT last_id, hash FROM audit_anchor WHERE id = 1`).Scan(&last, &prev)
	}
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	// Kimlik özetin içindedir; AUTOINCREMENT sayacı silinen son satırın kimliğini geri vermez.
	var seq int64
	if err := tx.QueryRowContext(ctx, `SELECT coalesce(max(seq), 0) FROM sqlite_sequence WHERE name = 'audit_log'`).Scan(&seq); err != nil {
		return err
	}
	id := max(last, seq) + 1
	at := l.now().UnixMilli()
	if _, err := tx.ExecContext(ctx, `INSERT INTO audit_log (id, at, client_id, client_name, action, result, detail, prev_hash, hash)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
		id, at, e.ClientID, e.ClientName, e.Action, e.Result, e.Detail, prev, rowHash(prev, id, at, e)); err != nil {
		return fmt.Errorf("audit: %w", err)
	}
	return tx.Commit()
}

// rowHash satırın özetidir; alanlar uzunluklarıyla yazılır ki sınırları kaydırılamasın.
func rowHash(prev []byte, id, at int64, e Entry) []byte {
	h := sha256.New()
	h.Write(prev)
	var n [8]byte
	num := func(v int64) {
		binary.BigEndian.PutUint64(n[:], uint64(v))
		h.Write(n[:])
	}
	num(id)
	num(at)
	for _, f := range []string{e.ClientID, e.ClientName, e.Action, e.Result, e.Detail} {
		num(int64(len(f)))
		h.Write([]byte(f))
	}
	return h.Sum(nil)
}

func clip(s string) string {
	n := 0
	for i := range s {
		if n == maxField {
			return s[:i]
		}
		n++
	}
	return s
}
