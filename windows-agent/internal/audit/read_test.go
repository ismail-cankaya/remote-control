package audit

import (
	"context"
	"fmt"
	"path/filepath"
	"slices"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

type clock struct{ t time.Time }

func (c *clock) now() time.Time { return c.t }

func openClock(t testing.TB) (*Log, *db.DB, *clock) {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	c := &clock{time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)}
	l, err := Open(d, c.now)
	if err != nil {
		t.Fatal(err)
	}
	return l, d, c
}

func write(t testing.TB, l *Log, c *clock, n int, step time.Duration) {
	t.Helper()
	for i := range n {
		e := Entry{ClientID: fmt.Sprintf("c:%d", i%2), ClientName: fmt.Sprintf("Cihaz %d", i%2), Action: "admin.settings.set", Result: ResultAllowed}
		if i%5 == 0 {
			e.Result = ResultDenied
		}
		if err := l.Write(context.Background(), e); err != nil {
			t.Fatal(err)
		}
		c.t = c.t.Add(step)
	}
}

func verify(t testing.TB, l *Log, known *Mark) Report {
	t.Helper()
	r, err := l.Verify(context.Background(), known)
	if err != nil {
		t.Fatal(err)
	}
	return r
}

func exec(t *testing.T, d *db.DB, q string, args ...any) {
	t.Helper()
	if _, err := d.Exec(q, args...); err != nil {
		t.Fatal(err)
	}
}

func TestListPagesAndFilters(t *testing.T) {
	l, _, c := openClock(t)
	start := c.t
	write(t, l, c, 25, time.Hour)
	ctx := context.Background()
	var ids []int64
	f := Filter{Limit: 10}
	for {
		rows, more, err := l.List(ctx, f)
		if err != nil {
			t.Fatal(err)
		}
		for _, r := range rows {
			ids = append(ids, r.ID)
		}
		if !more {
			break
		}
		f.Before = rows[len(rows)-1].ID
	}
	want := make([]int64, 25)
	for i := range want {
		want[i] = int64(25 - i)
	}
	if !slices.Equal(ids, want) {
		t.Fatalf("sayfalar = %v", ids)
	}
	count := func(f Filter) int {
		f.Limit = 100
		rows, _, err := l.List(ctx, f)
		if err != nil {
			t.Fatal(err)
		}
		return len(rows)
	}
	if n := count(Filter{Result: ResultDenied}); n != 5 {
		t.Errorf("reddedilen = %d", n)
	}
	if n := count(Filter{ClientID: "c:1"}); n != 12 {
		t.Errorf("cihaz = %d", n)
	}
	if n := count(Filter{From: start.Add(5 * time.Hour), To: start.Add(8 * time.Hour)}); n != 3 {
		t.Errorf("tarih = %d", n)
	}
	cl, err := l.Clients(ctx)
	if err != nil || len(cl) != 2 || cl[0] != (Client{"c:0", "Cihaz 0"}) {
		t.Fatalf("cihazlar = %v %v", cl, err)
	}
}

func TestVerifyFindsTampering(t *testing.T) {
	for name, tc := range map[string]struct {
		do   func(t *testing.T, d *db.DB)
		want Problem
	}{
		"değişen satır": {func(t *testing.T, d *db.DB) { exec(t, d, `UPDATE audit_log SET result = 'denied' WHERE id = 7`) }, Problem{ProblemChanged, 7, 7}},
		"değişen saat":  {func(t *testing.T, d *db.DB) { exec(t, d, `UPDATE audit_log SET at = at - 1 WHERE id = 7`) }, Problem{ProblemChanged, 7, 7}},
		"ortadan silme": {func(t *testing.T, d *db.DB) { exec(t, d, `DELETE FROM audit_log WHERE id IN (5, 6)`) }, Problem{ProblemMissing, 5, 6}},
		"baştan silme":  {func(t *testing.T, d *db.DB) { exec(t, d, `DELETE FROM audit_log WHERE id < 4`) }, Problem{ProblemMissing, 1, 3}},
		"sondan silme":  {func(t *testing.T, d *db.DB) { exec(t, d, `DELETE FROM audit_log WHERE id > 8`) }, Problem{ProblemMissing, 9, 10}},
		"özetiyle değiştirme": {func(t *testing.T, d *db.DB) {
			var prev []byte
			if err := d.QueryRow(`SELECT prev_hash FROM audit_log WHERE id = 7`).Scan(&prev); err != nil {
				t.Fatal(err)
			}
			e := Entry{ClientID: "x", ClientName: "x", Action: "x", Result: ResultAllowed}
			exec(t, d, `UPDATE audit_log SET at = 1, client_id = 'x', client_name = 'x', action = 'x', result = 'allowed', detail = '', hash = ? WHERE id = 7`, rowHash(prev, 7, 1, e))
		}, Problem{ProblemChanged, 8, 8}},
	} {
		t.Run(name, func(t *testing.T) {
			l, d, c := openClock(t)
			write(t, l, c, 10, time.Minute)
			if r := verify(t, l, nil); len(r.Problems) != 0 || r.Checked != 10 || r.Last.ID != 10 {
				t.Fatalf("sağlam günlük: %+v", r)
			}
			tc.do(t, d)
			if r := verify(t, l, nil); len(r.Problems) == 0 || r.Problems[0] != tc.want {
				t.Fatalf("bulunan %v, beklenen %v", r.Problems, tc.want)
			}
		})
	}
}

// Dosya silinip yeniden kurulursa zincir tutarlıdır; yalnız telefondaki son özet gösterir.
func TestKnownMarkDetectsRewrite(t *testing.T) {
	l, _, c := openClock(t)
	write(t, l, c, 10, time.Minute)
	known := verify(t, l, nil).Last
	write(t, l, c, 3, time.Minute)
	if r := verify(t, l, known); len(r.Problems) != 0 {
		t.Fatalf("yeni kayıt uyarı verdi: %v", r.Problems)
	}
	for _, n := range []int{0, 4, 20} {
		fresh, _, fc := openClock(t)
		fc.t = c.t
		write(t, fresh, fc, n, time.Minute)
		if r := verify(t, fresh, known); len(r.Problems) != 1 || r.Problems[0].Kind != ProblemRewrite {
			t.Fatalf("%d satırlık yeni günlük: %v", n, r.Problems)
		}
	}
}

func TestCleanupKeepsChain(t *testing.T) {
	l, d, c := openClock(t)
	write(t, l, c, 200, 24*time.Hour) // 200 gün
	old := &Mark{}
	*old = *verify(t, l, nil).Last
	n, err := l.Cleanup(context.Background())
	if err != nil || n != 20 {
		t.Fatalf("silinen = %d %v", n, err)
	}
	if r := verify(t, l, old); len(r.Problems) != 0 || r.Checked != 180 {
		t.Fatalf("silmeden sonra: %+v", r)
	}
	// Hepsinin süresi dolsa da zincir ve sayaç sürer; eski özet yanlış uyarı vermez.
	c.t = c.t.Add(400 * 24 * time.Hour)
	if _, err := l.Cleanup(context.Background()); err != nil {
		t.Fatal(err)
	}
	if r := verify(t, l, old); len(r.Problems) != 0 || r.Last != nil {
		t.Fatalf("boş günlük: %+v", r)
	}
	write(t, l, c, 2, time.Hour)
	if r := verify(t, l, old); len(r.Problems) != 0 || r.Last.ID != 202 {
		t.Fatalf("boşaldıktan sonra: %+v", r)
	}
	mark := verify(t, l, nil).Last
	// Yeni satırları silip silinmiş gibi göstermek
	exec(t, d, `UPDATE audit_anchor SET last_id = 203`)
	exec(t, d, `DELETE FROM audit_log`)
	if r := verify(t, l, mark); len(r.Problems) == 0 {
		t.Fatal("sahte silme fark edilmedi")
	}
}

func TestCleanupStopsAtFirstFreshRow(t *testing.T) {
	l, _, c := openClock(t)
	write(t, l, c, 2, time.Hour)
	c.t = c.t.Add(-300 * 24 * time.Hour) // saat geri alındı
	write(t, l, c, 2, time.Hour)
	c.t = c.t.Add(301 * 24 * time.Hour)
	if n, err := l.Cleanup(context.Background()); err != nil || n != 0 {
		t.Fatalf("ortadan silindi: %d %v", n, err)
	}
}

func BenchmarkHundredThousand(b *testing.B) {
	l, d, _ := openClock(b)
	tx, err := d.Begin()
	if err != nil {
		b.Fatal(err)
	}
	prev := make([]byte, 32)
	for i := int64(1); i <= 100_000; i++ {
		e := Entry{ClientID: fmt.Sprintf("c:%d", i%4), ClientName: "Telefon", Action: "admin.settings.set", Result: ResultAllowed}
		if i == 10 {
			e.Result = ResultDenied
		}
		h := rowHash(prev, i, i, e)
		if _, err := tx.Exec(`INSERT INTO audit_log VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`, i, i, e.ClientID, e.ClientName, e.Action, e.Result, e.Detail, prev, h); err != nil {
			b.Fatal(err)
		}
		prev = h
	}
	if err := tx.Commit(); err != nil {
		b.Fatal(err)
	}
	ctx := context.Background()
	for name, f := range map[string]Filter{"ilk sayfa": {}, "son sayfa": {Before: 60}, "seyrek sonuç": {Result: ResultDenied}} {
		b.Run(name, func(b *testing.B) {
			for b.Loop() {
				if rows, _, err := l.List(ctx, f); err != nil || len(rows) == 0 {
					b.Fatal(err)
				}
			}
		})
	}
	b.Run("cihazlar", func(b *testing.B) {
		for b.Loop() {
			if _, err := l.Clients(ctx); err != nil {
				b.Fatal(err)
			}
		}
	})
	b.Run("doğrulama", func(b *testing.B) {
		for b.Loop() {
			if r, err := l.Verify(ctx, nil); err != nil || len(r.Problems) != 0 {
				b.Fatal(r, err)
			}
		}
	})
}
