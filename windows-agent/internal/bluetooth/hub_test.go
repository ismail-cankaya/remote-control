package bluetooth

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

type fakeListener struct {
	in   chan net.Conn
	done chan struct{}
	once sync.Once
}

func (l *fakeListener) Accept() (net.Conn, error) {
	select {
	case c := <-l.in:
		return c, nil
	case <-l.done:
		return nil, net.ErrClosed
	}
}
func (l *fakeListener) Close() error   { l.once.Do(func() { close(l.done) }); return nil }
func (l *fakeListener) Addr() net.Addr { return Addr(0xC0FFEE000001) }

type radio struct {
	on, allowed atomic.Bool
	fail        atomic.Bool
	mu          sync.Mutex
	opened      []*fakeListener
}

func (r *radio) last() *fakeListener {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.opened[len(r.opened)-1]
}
func (r *radio) count() int { r.mu.Lock(); defer r.mu.Unlock(); return len(r.opened) }

func newHub(t *testing.T) (*Hub, *radio) {
	r := &radio{}
	r.on.Store(true)
	r.allowed.Store(true)
	h := NewHub(Options{
		Listen: func() (net.Listener, error) {
			if r.fail.Load() {
				return nil, errors.New("radyo meşgul")
			}
			l := &fakeListener{in: make(chan net.Conn), done: make(chan struct{})}
			r.mu.Lock()
			r.opened = append(r.opened, l)
			r.mu.Unlock()
			return l, nil
		},
		Radio: r.on.Load, Allowed: r.allowed.Load, Log: slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	t.Cleanup(func() { _ = h.Close() })
	return h, r
}

// dial, telefonun bağlanmasıdır; telefon ucunu ve ajanın aldığı bağlantıyı döner.
func dial(t *testing.T, h *Hub, r *radio) (net.Conn, net.Conn) {
	t.Helper()
	far, near := net.Pipe()
	r.last().in <- near
	got := make(chan net.Conn, 1)
	go func() {
		if c, err := h.Accept(); err == nil {
			got <- c
		}
	}()
	select {
	case c := <-got:
		return far, c
	case <-time.After(2 * time.Second):
		t.Fatal("bağlantı gelmedi")
		return nil, nil
	}
}

func closed(c net.Conn) bool {
	_ = c.SetReadDeadline(time.Now().Add(2 * time.Second))
	_, err := c.Read(make([]byte, 1))
	return errors.Is(err, io.EOF)
}

func TestHubRadyoGidipGelir(t *testing.T) {
	h, r := newHub(t)
	r.on.Store(false)
	h.check(false)
	if r.count() != 0 || h.LocalAddress() != "" {
		t.Fatal("radyo yokken dinledi")
	}
	r.on.Store(true)
	r.fail.Store(true)
	h.check(false)
	r.fail.Store(false)
	h.check(false)
	h.check(false)
	if r.count() != 1 || h.LocalAddress() != "C0:FF:EE:00:00:01" {
		t.Fatalf("bir dinleyici beklenirdi: %d %q", r.count(), h.LocalAddress())
	}
	h.check(true) // uykudan döndü
	if r.count() != 2 {
		t.Fatal("uykudan sonra yenilenmedi")
	}
	dial(t, h, r)
}

func TestHubAyarKapaninca(t *testing.T) {
	h, r := newHub(t)
	h.check(false)
	far, _ := dial(t, h, r)
	r.allowed.Store(false)
	h.check(false)
	if !closed(far) || h.LocalAddress() != "" {
		t.Fatal("ayar kapanınca bağlantı sürdü")
	}
}

func TestHubSinir(t *testing.T) {
	h, r := newHub(t)
	h.check(false)
	var first net.Conn
	for i := range MaxConns {
		_, c := dial(t, h, r)
		if i == 0 {
			first = c
		}
	}
	far, near := net.Pipe()
	r.last().in <- near
	if !closed(far) {
		t.Fatal("sınırı aşan bağlantı açık kaldı")
	}
	_ = first.Close()
	_ = first.Close() // iki kez kapanmak sayacı bozmaz
	dial(t, h, r)
}

func TestHubRunBiter(t *testing.T) {
	h, r := newHub(t)
	ctx, cancel := context.WithCancel(context.Background())
	end := make(chan struct{})
	go func() { h.Run(ctx); close(end) }()
	for r.count() == 0 {
		time.Sleep(time.Millisecond)
	}
	cancel()
	select {
	case <-end:
	case <-time.After(2 * time.Second):
		t.Fatal("Run bitmedi")
	}
	if _, err := h.Accept(); !errors.Is(err, net.ErrClosed) {
		t.Fatal(err)
	}
}
