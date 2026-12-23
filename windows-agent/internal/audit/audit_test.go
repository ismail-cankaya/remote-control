package audit

import (
	"bytes"
	"context"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

func openLog(t *testing.T) (*Log, *db.DB) {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	l, err := Open(d, func() time.Time { return time.UnixMilli(1000) })
	if err != nil {
		t.Fatal(err)
	}
	return l, d
}

// checkChain satırları baştan hesaplar.
func checkChain(t *testing.T, d *db.DB) int {
	t.Helper()
	rows, err := d.Query(`SELECT id, at, client_id, client_name, action, result, detail, prev_hash, hash FROM audit_log ORDER BY id`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	prev, n := make([]byte, 32), 0
	for rows.Next() {
		var id, at int64
		var e Entry
		var p, h []byte
		if err := rows.Scan(&id, &at, &e.ClientID, &e.ClientName, &e.Action, &e.Result, &e.Detail, &p, &h); err != nil {
			t.Fatal(err)
		}
		if !bytes.Equal(p, prev) || !bytes.Equal(h, rowHash(prev, id, at, e)) {
			t.Fatalf("zincir %d. satırda kopuk", id)
		}
		prev, n = h, n+1
	}
	return n
}

func TestConcurrentWritesStayChained(t *testing.T) {
	l, d := openLog(t)
	var wg sync.WaitGroup
	for range 20 {
		wg.Go(func() {
			if err := l.Write(context.Background(), Entry{ClientID: "c", Action: "a", Result: ResultAllowed, Detail: strings.Repeat("ş", 500)}); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if n := checkChain(t, d); n != 20 {
		t.Fatalf("satır %d", n)
	}
}

func TestDeletedLastRowIsNotReused(t *testing.T) {
	l, d := openLog(t)
	w := func() {
		if err := l.Write(context.Background(), Entry{Action: "a", Result: ResultAllowed}); err != nil {
			t.Fatal(err)
		}
	}
	w()
	w()
	if _, err := d.Exec(`DELETE FROM audit_log WHERE id = 2`); err != nil {
		t.Fatal(err)
	}
	w()
	var id int64
	if err := d.QueryRow(`SELECT max(id) FROM audit_log`).Scan(&id); err != nil || id != 3 {
		t.Fatalf("id=%d err=%v: silinen satırın boşluğu görünmeli", id, err)
	}
}

func TestFieldBoundariesAreHashed(t *testing.T) {
	a := rowHash(nil, 1, 1, Entry{ClientID: "ab", ClientName: "c"})
	if bytes.Equal(a, rowHash(nil, 1, 1, Entry{ClientID: "a", ClientName: "bc"})) {
		t.Fatal("alan sınırı özette yok")
	}
}

func TestWriteFailsWithoutDatabase(t *testing.T) {
	var none *Log
	if none.Write(context.Background(), Entry{Action: "a", Result: "b"}) == nil {
		t.Fatal("günlük yokken hata bekleniyordu")
	}
	l, d := openLog(t)
	d.Close()
	if l.Write(context.Background(), Entry{Action: "a", Result: "b"}) == nil {
		t.Fatal("kapalı veritabanında hata bekleniyordu")
	}
}
