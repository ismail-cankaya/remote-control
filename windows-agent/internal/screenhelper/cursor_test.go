package screenhelper

import (
	"strings"
	"sync"
	"testing"
	"time"
)

type fakeCursor struct {
	mu   sync.Mutex
	x, y int
	ok   bool
}

func (c *fakeCursor) set(x, y int, ok bool) { c.mu.Lock(); c.x, c.y, c.ok = x, y, ok; c.mu.Unlock() }
func (c *fakeCursor) get() (int, int, bool) { c.mu.Lock(); defer c.mu.Unlock(); return c.x, c.y, c.ok }

func cursorEvents(r *rig) []string {
	var out []string
	for _, e := range r.media.snapshot() {
		if strings.HasPrefix(e, "cursor ") {
			out = append(out, e)
		}
	}
	return out
}

// İmlecin yeri yalnız istenince, yalnız değişince ve durduğu ekrana göre gider (ADR-0115).
func TestCursorReporting(t *testing.T) {
	r := newRig(t, "Default", false)
	c := &fakeCursor{}
	c.set(960, 540, true)
	r.h.onInput(func() { r.h.d.Cursor = c.get })
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "low"})
	time.Sleep(3 * CursorEvery)
	if got := cursorEvents(r); len(got) != 0 {
		t.Fatalf("istenmeden gitti: %v", got)
	}

	r.call(t, "screen.cursor", map[string]any{"active": true})
	eventually(t, "ilk yer", func() bool { return len(cursorEvents(r)) == 1 })
	if got := cursorEvents(r)[0]; got != `cursor {"monitor":0,"x":0.50026,"y":0.50046}` {
		t.Fatalf("yer = %s", got)
	}
	time.Sleep(3 * CursorEvery)
	if n := len(cursorEvents(r)); n != 1 {
		t.Fatalf("kıpırdamadan %d kez gitti", n)
	}

	c.set(-1280, 0, true) // soldaki ikinci ekranın köşesi
	eventually(t, "ikinci ekran", func() bool { return len(cursorEvents(r)) == 2 })
	if got := cursorEvents(r)[1]; !strings.HasPrefix(got, `cursor {"monitor":1,"x":0.00039`) {
		t.Fatalf("yer = %s", got)
	}
	c.set(5000, 5000, true) // hiçbir ekranda değil
	time.Sleep(3 * CursorEvery)
	if n := len(cursorEvents(r)); n != 2 {
		t.Fatalf("ekran dışı %d kez gitti", n)
	}

	r.call(t, "screen.cursor", map[string]any{"active": false})
	c.set(10, 10, true)
	time.Sleep(3 * CursorEvery)
	if n := len(cursorEvents(r)); n != 2 {
		t.Fatalf("kapalıyken gitti: %d", n)
	}
}

// Güvenli masaüstünün görüntüsü gitmiyorsa imlecin yeri de gitmez.
func TestCursorHiddenOnSecureDesktop(t *testing.T) {
	r := newRig(t, "Winlogon", true)
	r.h.onInput(func() { r.h.d.Cursor = func() (int, int, bool) { return 5, 5, true } })
	r.call(t, "screen.configure", map[string]any{"monitor": 0, "quality": "low"})
	r.call(t, "screen.cursor", map[string]any{"active": true})
	time.Sleep(3 * CursorEvery)
	if got := cursorEvents(r); len(got) != 0 {
		t.Fatalf("güvenli masaüstünde gitti: %v", got)
	}
	r.call(t, "screen.setApproved", map[string]any{"approved": true})
	eventually(t, "onaydan sonra", func() bool { return len(cursorEvents(r)) == 1 })
}
