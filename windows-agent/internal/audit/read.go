package audit

import (
	"bytes"
	"context"
	"crypto/sha256"
	"database/sql"
	"errors"
	"fmt"
	"strings"
	"time"
)

const (
	// Retention'dan eski kayıtlar silinir.
	Retention = 180 * 24 * time.Hour

	MaxPage     = 100
	defaultPage = 50

	verifyBatch  = 2000
	maxProblems  = 20
	cleanupEvery = 6 * time.Hour
)

// schema2: silinen son satırın özeti. Zincir silmeden sonra oradan sürer.
const schema2 = `CREATE TABLE audit_anchor (
	id INTEGER PRIMARY KEY CHECK (id = 1),
	last_id INTEGER NOT NULL,
	last_at INTEGER NOT NULL,
	hash BLOB NOT NULL
);
CREATE INDEX audit_log_client ON audit_log (client_id, id);`

// Row, günlüğün bir satırıdır.
type Row struct {
	ID int64
	At time.Time
	Entry
}

// Filter, List'in süzgecidir; boş alan süzmez.
type Filter struct {
	From, To time.Time // To dahil değildir
	ClientID string
	Result   string
	Before   int64 // yalnız bu kimlikten eskiler (sonraki sayfa)
	Limit    int   // 0 → 50, en çok MaxPage
}

// List en yeniden eskiye bir sayfa döner; more: daha eskisi var.
func (l *Log) List(ctx context.Context, f Filter) (rows []Row, more bool, err error) {
	if l == nil {
		return nil, false, errors.New("audit: günlük yok")
	}
	if f.Limit <= 0 {
		f.Limit = defaultPage
	}
	f.Limit = min(f.Limit, MaxPage)
	var where []string
	var args []any
	add := func(cond string, v any) { where, args = append(where, cond), append(args, v) }
	if !f.From.IsZero() {
		add("at >= ?", f.From.UnixMilli())
	}
	if !f.To.IsZero() {
		add("at < ?", f.To.UnixMilli())
	}
	if f.ClientID != "" {
		add("client_id = ?", f.ClientID)
	}
	if f.Result != "" {
		add("result = ?", f.Result)
	}
	if f.Before > 0 {
		add("id < ?", f.Before)
	}
	q := `SELECT id, at, client_id, client_name, action, result, detail FROM audit_log`
	if len(where) > 0 {
		q += " WHERE " + strings.Join(where, " AND ")
	}
	rs, err := l.db.QueryContext(ctx, q+" ORDER BY id DESC LIMIT ?", append(args, f.Limit+1)...)
	if err != nil {
		return nil, false, err
	}
	defer rs.Close()
	for rs.Next() {
		var r Row
		var at int64
		if err := rs.Scan(&r.ID, &at, &r.ClientID, &r.ClientName, &r.Action, &r.Result, &r.Detail); err != nil {
			return nil, false, err
		}
		r.At = time.UnixMilli(at)
		rows = append(rows, r)
	}
	if err := rs.Err(); err != nil {
		return nil, false, err
	}
	if len(rows) > f.Limit {
		return rows[:f.Limit], true, nil
	}
	return rows, false, nil
}

// Client, günlükte satırı olan bir cihazdır.
type Client struct{ ID, Name string }

// Clients günlükte geçen cihazları son adlarıyla döner.
func (l *Log) Clients(ctx context.Context) ([]Client, error) {
	rs, err := l.db.QueryContext(ctx, `SELECT a.client_id, a.client_name FROM audit_log a
		JOIN (SELECT max(id) AS id FROM audit_log GROUP BY client_id) m ON m.id = a.id ORDER BY a.id DESC LIMIT 100`)
	if err != nil {
		return nil, err
	}
	defer rs.Close()
	var out []Client
	for rs.Next() {
		var c Client
		if err := rs.Scan(&c.ID, &c.Name); err != nil {
			return nil, err
		}
		out = append(out, c)
	}
	return out, rs.Err()
}

// Mark, bir satırın özetidir. Yönetici telefonu son satırınkini saklar: günlük baştan
// yazılırsa zincir kendi içinde tutarlı olsa da Mark uyuşmaz.
type Mark struct {
	ID   int64
	At   time.Time
	Hash []byte
}

// Sorun türleri.
const (
	ProblemChanged = "changed" // satırın içeriği ya da zinciri değişmiş
	ProblemMissing = "missing" // From-To arası satırlar yok
	ProblemRewrite = "rewritten"
)

// Problem, doğrulamanın bulduğu bir bozukluktur.
type Problem struct {
	Kind     string
	From, To int64
}

// Report, doğrulamanın sonucudur. Problems en çok 20 satırdır.
type Report struct {
	Checked  int64
	Problems []Problem
	Last     *Mark // son satır; günlük boşsa nil
}

type anchor struct {
	id, at int64
	hash   []byte
}

func (l *Log) anchor(ctx context.Context) (anchor, error) {
	a := anchor{hash: make([]byte, sha256.Size)}
	err := l.db.QueryRowContext(ctx, `SELECT last_id, last_at, hash FROM audit_anchor WHERE id = 1`).Scan(&a.id, &a.at, &a.hash)
	if errors.Is(err, sql.ErrNoRows) {
		return a, nil
	}
	return a, err
}

// Verify zinciri baştan sona hesaplar. known, telefonun daha önce gördüğü son satırdır.
// Satırlar parça parça okunur; arada yeni kayıt yazılabilir.
func (l *Log) Verify(ctx context.Context, known *Mark) (Report, error) {
	if l == nil {
		return Report{}, errors.New("audit: günlük yok")
	}
	l.verify.Lock() // silme araya girmesin
	defer l.verify.Unlock()
	var rep Report
	problem := func(kind string, from, to int64) {
		if len(rep.Problems) < maxProblems {
			rep.Problems = append(rep.Problems, Problem{kind, from, to})
		}
	}
	a, err := l.anchor(ctx)
	if err != nil {
		return rep, err
	}
	// Sayaç okumadan önce alınır: okurken yazılan satır eksik sayılmaz.
	var seq int64
	if err := l.db.QueryRowContext(ctx, `SELECT coalesce(max(seq), 0) FROM sqlite_sequence WHERE name = 'audit_log'`).Scan(&seq); err != nil {
		return rep, err
	}
	prev, last := a.hash, a.id
	knownOK := known == nil
	if known != nil && known.ID <= a.id {
		// Süresi dolup silinmiş olabilir. Yeni bir satırsa silinmiş olamazdı.
		switch {
		case known.ID == a.id:
			knownOK = bytes.Equal(known.Hash, a.hash)
		default:
			knownOK = l.now().Sub(known.At) >= Retention-cleanupEvery
		}
	}
	for {
		n, err := l.batch(ctx, last, func(id, at int64, e Entry, p, h []byte) {
			if id != last+1 {
				problem(ProblemMissing, last+1, id-1)
			} else if !bytes.Equal(p, prev) {
				problem(ProblemChanged, id, id)
			}
			if !bytes.Equal(h, rowHash(p, id, at, e)) {
				problem(ProblemChanged, id, id)
			}
			if known != nil && id == known.ID {
				knownOK = bytes.Equal(h, known.Hash)
			}
			prev, last = h, id
			rep.Last = &Mark{ID: id, At: time.UnixMilli(at), Hash: h}
			rep.Checked++
		})
		if err != nil {
			return rep, err
		}
		if n < verifyBatch {
			break
		}
	}
	if seq > last {
		problem(ProblemMissing, last+1, seq)
	}
	if !knownOK {
		problem(ProblemRewrite, known.ID, known.ID)
	}
	return rep, nil
}

func (l *Log) batch(ctx context.Context, after int64, f func(id, at int64, e Entry, prev, hash []byte)) (int, error) {
	rs, err := l.db.QueryContext(ctx, `SELECT id, at, client_id, client_name, action, result, detail, prev_hash, hash
		FROM audit_log WHERE id > ? ORDER BY id LIMIT ?`, after, verifyBatch)
	if err != nil {
		return 0, err
	}
	defer rs.Close()
	n := 0
	for rs.Next() {
		var id, at int64
		var e Entry
		var p, h []byte
		if err := rs.Scan(&id, &at, &e.ClientID, &e.ClientName, &e.Action, &e.Result, &e.Detail, &p, &h); err != nil {
			return n, err
		}
		f(id, at, e, p, h)
		n++
	}
	return n, rs.Err()
}

// Cleanup süresi dolan satırları baştan siler; silinen son satırın özeti audit_anchor'da kalır.
// Süresi dolmamış ilk satırda durur: zincirin ortası hiç silinmez.
func (l *Log) Cleanup(ctx context.Context) (int64, error) {
	l.verify.Lock()
	defer l.verify.Unlock()
	cutoff := l.now().Add(-Retention).UnixMilli()
	tx, err := l.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	var firstKept sql.NullInt64
	if err := tx.QueryRowContext(ctx, `SELECT min(id) FROM audit_log WHERE at >= ?`, cutoff).Scan(&firstKept); err != nil {
		return 0, err
	}
	q, args := `SELECT id, at, hash FROM audit_log`, []any{}
	if firstKept.Valid {
		q, args = q+` WHERE id < ?`, append(args, firstKept.Int64)
	}
	var a anchor
	err = tx.QueryRowContext(ctx, q+` ORDER BY id DESC LIMIT 1`, args...).Scan(&a.id, &a.at, &a.hash)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	if err != nil {
		return 0, err
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO audit_anchor (id, last_id, last_at, hash) VALUES (1, ?, ?, ?)
		ON CONFLICT (id) DO UPDATE SET last_id = excluded.last_id, last_at = excluded.last_at, hash = excluded.hash`, a.id, a.at, a.hash); err != nil {
		return 0, fmt.Errorf("audit: %w", err)
	}
	res, err := tx.ExecContext(ctx, `DELETE FROM audit_log WHERE id <= ?`, a.id)
	if err != nil {
		return 0, err
	}
	n, _ := res.RowsAffected()
	return n, tx.Commit()
}

// RunCleanup açılışta ve düzenli olarak Cleanup çalıştırır; ctx bitince döner.
func (l *Log) RunCleanup(ctx context.Context, report func(n int64, err error)) {
	t := time.NewTicker(cleanupEvery)
	defer t.Stop()
	for {
		if n, err := l.Cleanup(ctx); ctx.Err() == nil && (n > 0 || err != nil) {
			report(n, err)
		}
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
	}
}
