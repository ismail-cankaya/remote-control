package db

import (
	"errors"
	"path/filepath"
	"testing"
)

func open(t *testing.T, path string) *DB {
	t.Helper()
	d, err := Open(path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	return d
}

func TestMigrateKeepsDataAndRunsOnlyNewSteps(t *testing.T) {
	path := filepath.Join(t.TempDir(), "boşluklu ad %20#?", "..", "data ş.db")
	d := open(t, path)
	one := `CREATE TABLE a (x TEXT); INSERT INTO a VALUES ('ilk')`
	if err := d.Migrate("a", one); err != nil {
		t.Fatal(err)
	}
	if err := d.Migrate("b", `CREATE TABLE b (y TEXT)`); err != nil {
		t.Fatal(err)
	}
	d.Close()

	d = open(t, path)
	if err := d.Migrate("a", one, `ALTER TABLE a ADD COLUMN z INTEGER NOT NULL DEFAULT 7`); err != nil {
		t.Fatal(err)
	}
	var x string
	var z, n int
	if err := d.QueryRow(`SELECT x, z, (SELECT count(*) FROM a) FROM a`).Scan(&x, &z, &n); err != nil || x != "ilk" || z != 7 || n != 1 {
		t.Fatalf("x=%q z=%d n=%d err=%v", x, z, n, err)
	}
}

func TestFailedMigrationLeavesNothing(t *testing.T) {
	d := open(t, filepath.Join(t.TempDir(), "data.db"))
	if err := d.Migrate("a", `CREATE TABLE a (x TEXT)`, `BOZUK`); err == nil {
		t.Fatal("hata bekleniyordu")
	}
	if err := d.Migrate("a", `CREATE TABLE a (x TEXT)`); err != nil {
		t.Fatalf("yarım şema kaldı: %v", err)
	}
}

func TestNewerSchemaIsRefused(t *testing.T) {
	d := open(t, filepath.Join(t.TempDir(), "data.db"))
	if err := d.Migrate("a", `CREATE TABLE a (x TEXT)`, `INSERT INTO a VALUES ('kalır')`); err != nil {
		t.Fatal(err)
	}
	if err := d.Migrate("a", `CREATE TABLE a (x TEXT)`); !errors.Is(err, ErrNewerSchema) {
		t.Fatalf("err=%v", err)
	}
	var n int
	if err := d.QueryRow(`SELECT count(*) FROM a`).Scan(&n); err != nil || n != 1 {
		t.Fatalf("veri korunmadı: %d %v", n, err)
	}
}

func BenchmarkOpen(b *testing.B) {
	path := filepath.Join(b.TempDir(), "data.db")
	for b.Loop() {
		d, err := Open(path)
		if err != nil {
			b.Fatal(err)
		}
		d.Close()
	}
}
