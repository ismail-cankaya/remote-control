package shade

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"sync"
	"testing"
	"time"
)

type fakeConn struct {
	mu     sync.Mutex
	calls  []string
	err    error
	closed bool
	done   chan struct{}
}

func (c *fakeConn) Call(_ context.Context, method string, _ any) (json.RawMessage, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.calls = append(c.calls, method)
	return json.RawMessage(`{}`), c.err
}
func (c *fakeConn) Close() error          { c.mu.Lock(); defer c.mu.Unlock(); c.closed = true; return nil }
func (c *fakeConn) Done() <-chan struct{} { return c.done }
func (c *fakeConn) isClosed() bool        { c.mu.Lock(); defer c.mu.Unlock(); return c.closed }

func TestManager(t *testing.T) {
	var conns []*fakeConn
	var fail error
	m := New(func(context.Context, uint32) (*Launched, error) {
		if fail != nil {
			return nil, fail
		}
		c := &fakeConn{}
		conns = append(conns, c)
		return &Launched{Conn: c, Kill: func() error { return nil }}, nil
	}, slog.New(slog.NewTextHandler(io.Discard, nil)))
	ctx := t.Context()
	if err := m.Hide(ctx, 1); err != nil || len(conns) != 0 {
		t.Fatal("kapatmak için süreç açıldı")
	}
	show := func() error { _, err := m.Call(ctx, 1, "shade.show", nil); return err }
	if show() != nil || show() != nil || len(conns) != 1 || len(conns[0].calls) != 2 {
		t.Fatalf("aynı süreç kullanılmadı: %v", conns)
	}
	// Süreç öldürüldü: aynı istekte yeniden açılır.
	if _, err := m.Wait(ctx, 1, nil); err != nil || m.Lost(1) {
		t.Fatal("bekleyiş", err)
	}
	if _, err := m.Wait(ctx, 2, nil); err == nil || len(conns) != 1 {
		t.Fatal("bekleyiş süreç açtı")
	}
	conns[0].err, conns[0].done = errors.New("kapandı"), make(chan struct{})
	close(conns[0].done)
	if err := show(); err != nil || len(conns) != 2 || !conns[0].isClosed() {
		t.Fatalf("yeniden açılmadı: %v", err)
	}
	if !m.Lost(1) || m.Lost(1) {
		t.Fatal("kapatılan süreç bir kez bildirilmedi")
	}
	conns[1].err, fail = errors.New("kapandı"), errors.New("başlatılamadı")
	if err := show(); !errors.Is(err, fail) {
		t.Fatalf("hata iletilmedi: %v", err)
	}
	fail = nil
	m.idle = 10 * time.Millisecond
	if show() != nil || m.Hide(ctx, 1) != nil {
		t.Fatal("kapatılamadı")
	}
	for end := time.Now().Add(5 * time.Second); !conns[2].isClosed(); time.Sleep(5 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatal("boştaki süreç kapanmadı")
		}
	}
	_ = show()
	m.Close()
	if !conns[3].isClosed() {
		t.Fatal("Close süreci bıraktı")
	}
}
