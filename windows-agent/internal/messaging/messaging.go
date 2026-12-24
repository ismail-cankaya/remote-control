// Package messaging, bilgisayar ile eşleşmiş kumandalar arasındaki düz metin mesajları saklar
// (ADR-0066). Her kumandanın ayrı konuşması vardır; sıra, veritabanının verdiği numaradır.
package messaging

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"strings"
	"time"
	"unicode/utf8"

	"remotecontrol/windows-agent/internal/db"
)

const (
	// MaxText bir mesajın en çok karakter sayısıdır.
	MaxText = 4000
	// MaxPage bir sayfadaki en çok mesajdır.
	MaxPage     = 100
	defaultPage = 50
	maxKey      = 64
	// keepFor mesajın saklanma süresidir.
	keepFor = 30 * 24 * time.Hour
	// maxStored konuşma başına sınırdır; aşınca en eskiler silinir.
	maxStored = 10_000
	// maxPageBytes, sayfanın Bluetooth'un mesaj sınırına (256 KB) da sığmasını sağlar.
	maxPageBytes = 180 << 10
)

var (
	ErrInvalidText = errors.New("mesaj boş ya da çok uzun")
	ErrInvalidKey  = errors.New("key geçersiz ya da başka bir metinle kullanılmış")
)

// Message tek mesajdır. Key'i gönderen seçer: aynı key ikinci kez kaydedilmez.
type Message struct {
	ID     int64
	Key    string
	FromPC bool
	Text   string
	At     time.Time
	Read   bool // karşı taraf okudu
}

// Conversation bir kumandanın konuşma özetidir (bilgisayardan bakınca).
type Conversation struct {
	ClientID string
	Last     Message
	Unread   int
}

// Store mesaj deposudur.
type Store struct {
	db  *db.DB
	now func() time.Time
}

const schema1 = `CREATE TABLE messages (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	client_id TEXT NOT NULL,
	key TEXT NOT NULL,
	from_pc INTEGER NOT NULL,
	text TEXT NOT NULL,
	at INTEGER NOT NULL,
	read_at INTEGER,
	UNIQUE (client_id, from_pc, key)
);
CREATE INDEX messages_client ON messages (client_id, id);
CREATE INDEX messages_unread ON messages (client_id, from_pc) WHERE read_at IS NULL;
CREATE INDEX messages_at ON messages (at);`

// schema2: bilgisayarda bildirimi gösterilen son mesaj; yeniden başlayınca yinelenmesin.
const schema2 = `CREATE TABLE message_notified (
	client_id TEXT PRIMARY KEY,
	up_to INTEGER NOT NULL
);`

// Open tabloları hazırlar. now nil ise time.Now.
func Open(d *db.DB, now func() time.Time) (*Store, error) {
	if now == nil {
		now = time.Now
	}
	if err := d.Migrate("messaging", schema1, schema2); err != nil {
		return nil, err
	}
	return &Store{db: d, now: now}, nil
}

const columns = `id, key, from_pc, text, at, read_at IS NOT NULL`

func scan(r interface{ Scan(...any) error }, extra ...any) (m Message, err error) {
	var at int64
	err = r.Scan(append([]any{&m.ID, &m.Key, &m.FromPC, &m.Text, &at, &m.Read}, extra...)...)
	m.At = time.UnixMilli(at)
	return m, err
}

// Send mesajı kaydeder. Aynı key ile yinelenen istek ilk kaydı döner ve fresh false olur:
// yanıtı kaybolan gönderim güvenle yinelenebilir.
func (s *Store) Send(ctx context.Context, client string, fromPC bool, key, text string) (m Message, fresh bool, err error) {
	if key == "" || len(key) > maxKey {
		return m, false, ErrInvalidKey
	}
	if strings.TrimSpace(text) == "" || !utf8.ValidString(text) || utf8.RuneCountInString(text) > MaxText || strings.ContainsRune(text, 0) {
		return m, false, ErrInvalidText
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return m, false, err
	}
	defer tx.Rollback()
	res, err := tx.ExecContext(ctx, `INSERT INTO messages (client_id, key, from_pc, text, at) VALUES (?, ?, ?, ?, ?)
		ON CONFLICT (client_id, from_pc, key) DO NOTHING`, client, key, fromPC, text, s.now().UnixMilli())
	if err != nil {
		return m, false, err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return m, false, err
	}
	m, err = scan(tx.QueryRowContext(ctx, `SELECT `+columns+` FROM messages WHERE client_id = ? AND from_pc = ? AND key = ?`, client, fromPC, key))
	if err != nil {
		return m, false, err
	}
	if m.Text != text {
		return Message{}, false, ErrInvalidKey
	}
	if n > 0 {
		if _, err := tx.ExecContext(ctx, `DELETE FROM messages WHERE client_id = ? AND id <=
			(SELECT id FROM messages WHERE client_id = ? ORDER BY id DESC LIMIT 1 OFFSET ?)`, client, client, maxStored); err != nil {
			return m, false, err
		}
	}
	return m, n > 0, tx.Commit()
}

// List, before'dan (0: en sondan) geriye en çok limit mesajı eskiden yeniye verir.
func (s *Store) List(ctx context.Context, client string, before int64, limit int) (list []Message, more bool, err error) {
	if limit <= 0 {
		limit = defaultPage
	}
	limit = min(limit, MaxPage)
	rows, err := s.db.QueryContext(ctx, `SELECT `+columns+` FROM messages
		WHERE client_id = ? AND (? = 0 OR id < ?) ORDER BY id DESC LIMIT ?`, client, before, before, limit+1)
	if err != nil {
		return nil, false, err
	}
	defer rows.Close()
	size := 0
	for rows.Next() {
		m, err := scan(rows)
		if err != nil {
			return nil, false, err
		}
		b, _ := json.Marshal(m.Text) // kaçışlar metni büyütür
		size += len(b) + 200
		if len(list) == limit || (len(list) > 0 && size > maxPageBytes) {
			more = true
			break
		}
		list = append(list, m)
	}
	if err := rows.Err(); err != nil {
		return nil, false, err
	}
	for i, j := 0, len(list)-1; i < j; i, j = i+1, j-1 {
		list[i], list[j] = list[j], list[i]
	}
	return list, more, nil
}

// Read, okuyanın karşı taraftan aldığı upTo'ya kadarki mesajları okundu yapar.
func (s *Store) Read(ctx context.Context, client string, byPC bool, upTo int64) (changed bool, err error) {
	res, err := s.db.ExecContext(ctx, `UPDATE messages SET read_at = ? WHERE client_id = ? AND from_pc = ? AND id <= ? AND read_at IS NULL`,
		s.now().UnixMilli(), client, !byPC, upTo)
	if err != nil {
		return false, err
	}
	n, err := res.RowsAffected()
	return n > 0, err
}

// Unread, okuyanın okumadığı mesaj sayısıdır.
func (s *Store) Unread(ctx context.Context, client string, byPC bool) (n int, err error) {
	err = s.db.QueryRowContext(ctx, `SELECT count(*) FROM messages WHERE client_id = ? AND from_pc = ? AND read_at IS NULL`, client, !byPC).Scan(&n)
	return n, err
}

// Newest, okuyanın okumadığı en yeni mesaj ve okunmamış sayısıdır; hepsi okunduysa n 0'dır.
func (s *Store) Newest(ctx context.Context, client string, byPC bool) (m Message, n int, err error) {
	m, err = scan(s.db.QueryRowContext(ctx, `SELECT `+columns+`, count(*) OVER () FROM messages
		WHERE client_id = ? AND from_pc = ? AND read_at IS NULL ORDER BY id DESC LIMIT 1`, client, !byPC), &n)
	if errors.Is(err, sql.ErrNoRows) {
		return Message{}, 0, nil
	}
	return m, n, err
}

// Notified, kumandadan gelip bilgisayarda bildirimi gösterilen son mesajdır.
func (s *Store) Notified(ctx context.Context, client string) (upTo int64, err error) {
	err = s.db.QueryRowContext(ctx, `SELECT up_to FROM message_notified WHERE client_id = ?`, client).Scan(&upTo)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, nil
	}
	return upTo, err
}

// SetNotified bildirimi gösterilen son mesajı yazar.
func (s *Store) SetNotified(ctx context.Context, client string, upTo int64) error {
	_, err := s.db.ExecContext(ctx, `INSERT INTO message_notified (client_id, up_to) VALUES (?, ?)
		ON CONFLICT (client_id) DO UPDATE SET up_to = max(up_to, excluded.up_to)`, client, upTo)
	return err
}

// Conversations her konuşmanın son mesajıdır; en yenisi başta.
func (s *Store) Conversations(ctx context.Context) (list []Conversation, err error) {
	rows, err := s.db.QueryContext(ctx, `SELECT `+columns+`, client_id,
		(SELECT count(*) FROM messages u WHERE u.client_id = m.client_id AND u.from_pc = 0 AND u.read_at IS NULL)
		FROM messages m WHERE id IN (SELECT max(id) FROM messages GROUP BY client_id) ORDER BY id DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var c Conversation
		if c.Last, err = scan(rows, &c.ClientID, &c.Unread); err != nil {
			return nil, err
		}
		list = append(list, c)
	}
	return list, rows.Err()
}

// Delete, eşleşmesi kaldırılan kumandanın konuşmasını siler.
func (s *Store) Delete(ctx context.Context, client string) error {
	if _, err := s.db.ExecContext(ctx, `DELETE FROM messages WHERE client_id = ?`, client); err != nil {
		return err
	}
	_, err := s.db.ExecContext(ctx, `DELETE FROM message_notified WHERE client_id = ?`, client)
	return err
}

// Cleanup süresi dolan mesajları ve artık eşleşmiş olmayan kumandaların konuşmalarını siler.
func (s *Store) Cleanup(ctx context.Context, paired []string) (int64, error) {
	keep, err := json.Marshal(append([]string{}, paired...))
	if err != nil {
		return 0, err
	}
	res, err := s.db.ExecContext(ctx, `DELETE FROM messages WHERE at < ? OR client_id NOT IN (SELECT value FROM json_each(?))`,
		s.now().Add(-keepFor).UnixMilli(), string(keep))
	if err != nil {
		return 0, err
	}
	if _, err := s.db.ExecContext(ctx, `DELETE FROM message_notified WHERE client_id NOT IN (SELECT value FROM json_each(?))`, string(keep)); err != nil {
		return 0, err
	}
	return res.RowsAffected()
}

// Run açılışta ve altı saatte bir temizler; ctx bitince döner.
func (s *Store) Run(ctx context.Context, paired func() []string, report func(n int64, err error)) {
	t := time.NewTicker(6 * time.Hour)
	defer t.Stop()
	for {
		if n, err := s.Cleanup(ctx, paired()); (n > 0 || err != nil) && ctx.Err() == nil {
			report(n, err)
		}
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		}
	}
}
