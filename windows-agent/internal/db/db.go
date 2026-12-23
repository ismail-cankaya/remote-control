// Package db, ajanın SQLite veritabanıdır (ADR-0064). Şema numarası modül başınadır: her
// modül yalnız kendi tablolarını kurar ve yükseltir.
package db

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"net/url"
	"path/filepath"
	"time"

	_ "modernc.org/sqlite" // "sqlite" sürücüsü
)

// ErrNewerSchema: dosyadaki şema bu sürümün bildiğinden yeni; modül kapalı kalmalı.
var ErrNewerSchema = errors.New("db: şema bu sürümden yeni")

// DB, tek bağlantılı veritabanıdır: yazmalar sıraya girer.
type DB struct{ *sql.DB }

// Open dosyayı açar, yoksa oluşturur. Klasörün izinleri çağıranın sorumluluğudur (secdir).
func Open(path string) (*DB, error) {
	abs, err := filepath.Abs(path)
	if err != nil {
		return nil, err
	}
	q := url.Values{"_pragma": {"busy_timeout(5000)", "journal_mode(WAL)", "synchronous(FULL)", "foreign_keys(1)"}}
	u := url.URL{Scheme: "file", Path: "/" + filepath.ToSlash(abs), RawQuery: q.Encode()}
	s, err := sql.Open("sqlite", u.String())
	if err != nil {
		return nil, err
	}
	s.SetMaxOpenConns(1)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if _, err := s.ExecContext(ctx, `CREATE TABLE IF NOT EXISTS schema_versions (module TEXT PRIMARY KEY, version INTEGER NOT NULL)`); err != nil {
		s.Close()
		return nil, fmt.Errorf("veritabanı açılamadı: %w", err)
	}
	return &DB{s}, nil
}

// Migrate, module'ün eksik adımlarını tek işlemde uygular; steps[i] şemayı i+1'e getirir.
// Yayınlanmış adım değiştirilmez, yenisi sona eklenir.
func (d *DB) Migrate(module string, steps ...string) error {
	tx, err := d.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var have int
	err = tx.QueryRow(`SELECT version FROM schema_versions WHERE module = ?`, module).Scan(&have)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	if have > len(steps) {
		return fmt.Errorf("%w: %s %d > %d", ErrNewerSchema, module, have, len(steps))
	}
	if have == len(steps) {
		return nil
	}
	for i, s := range steps[have:] {
		if _, err := tx.Exec(s); err != nil {
			return fmt.Errorf("%s şeması %d: %w", module, have+i+1, err)
		}
	}
	if _, err := tx.Exec(`INSERT INTO schema_versions (module, version) VALUES (?, ?)
		ON CONFLICT (module) DO UPDATE SET version = excluded.version`, module, len(steps)); err != nil {
		return err
	}
	return tx.Commit()
}
