package session

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
)

// --- sahte saat ---

type waiter struct {
	at time.Time
	ch chan time.Time
}

type fakeClock struct {
	mu      sync.Mutex
	now     time.Time
	waiters []waiter
}

func (c *fakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *fakeClock) After(d time.Duration) <-chan time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	ch := make(chan time.Time, 1)
	c.waiters = append(c.waiters, waiter{c.now.Add(d), ch})
	return ch
}

func (c *fakeClock) Advance(d time.Duration) {
	c.mu.Lock()
	c.now = c.now.Add(d)
	var keep []waiter
	for _, w := range c.waiters {
		if !w.at.After(c.now) {
			w.ch <- c.now
		} else {
			keep = append(keep, w)
		}
	}
	c.waiters = keep
	c.mu.Unlock()
}

// waitFor, yöneticinin verilen ana kadar beklemeye başlamasını bekler.
func (c *fakeClock) waitFor(t *testing.T, at time.Time) {
	t.Helper()
	eventually(t, "saat bekleyicisi "+at.Format(time.TimeOnly), func() bool {
		c.mu.Lock()
		defer c.mu.Unlock()
		for _, w := range c.waiters {
			if w.at.Equal(at) {
				return true
			}
		}
		return false
	})
}

func eventually(t *testing.T, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatalf("zaman aşımı: %s", what)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

// --- sahte platform ve yardımcı ---

type fakeProc struct {
	session uint32
	args    []string
	exited  chan struct{}
	once    sync.Once
	killed  bool
	client  *ipc.ClientConn
	mu      sync.Mutex
}

func (p *fakeProc) PID() uint32 { return uint32(os.Getpid()) }
func (p *fakeProc) Wait() error { <-p.exited; return nil }
func (p *fakeProc) Kill() error {
	p.mu.Lock()
	p.killed = true
	p.mu.Unlock()
	p.crash()
	return nil
}
func (p *fakeProc) crash() {
	p.once.Do(func() {
		p.mu.Lock()
		if p.client != nil {
			p.client.Close()
		}
		p.mu.Unlock()
		close(p.exited)
	})
}
func (p *fakeProc) wasKilled() bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.killed
}

type fakePlatform struct {
	t       *testing.T
	mu      sync.Mutex
	session uint32
	user    string
	ok      bool
	procs   []*fakeProc
	handler ipc.Handler
}

func (f *fakePlatform) ConsoleSession() (uint32, *windows.SID, string, bool) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if !f.ok {
		return 0, nil, "", false
	}
	tu, _ := windows.GetCurrentProcessToken().GetTokenUser()
	sid, _ := tu.User.Sid.Copy()
	return f.session, sid, f.user, true
}

func (f *fakePlatform) Launch(session uint32, exe string, args []string) (Process, error) {
	p := &fakeProc{session: session, args: args, exited: make(chan struct{})}
	f.mu.Lock()
	f.procs = append(f.procs, p)
	h := f.handler
	f.mu.Unlock()
	if len(args) != 4 || args[0] != "--pipe" || args[2] != "--lang" || args[3] != "tr" {
		return nil, errors.New("beklenmeyen argümanlar")
	}
	go func() {
		c, err := ipc.Dial(args[1], func(ipc.ServerInfo) error { return nil })
		if err != nil {
			p.crash()
			return
		}
		p.mu.Lock()
		p.client = c
		p.mu.Unlock()
		c.Serve(context.Background(), h)
		p.crash()
	}()
	return p, nil
}

func (f *fakePlatform) set(session uint32, ok bool) {
	f.mu.Lock()
	f.session, f.ok = session, ok
	f.mu.Unlock()
}

func (f *fakePlatform) launches() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.procs)
}

func (f *fakePlatform) proc(i int) *fakeProc {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.procs[i]
}

func infoHandler(ctx context.Context, method string, _ json.RawMessage) (any, *protocol.Error) {
	return map[string]any{"method": method}, nil
}

var t0 = time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)

func start(t *testing.T, ok bool, h ipc.Handler) (*Manager, *fakePlatform, *fakeClock) {
	t.Helper()
	if h == nil {
		h = infoHandler
	}
	p := &fakePlatform{t: t, session: 1, user: "İsmail", ok: ok, handler: h}
	clk := &fakeClock{now: t0}
	m := NewManager(p, `C:\rc\rc-session.exe`, slog.New(slog.NewTextHandler(io.Discard, nil)), clk)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { m.Run(ctx); close(done) }()
	t.Cleanup(func() {
		cancel()
		select {
		case <-done:
		case <-time.After(5 * time.Second):
			t.Error("Run durmadı")
		}
	})
	return m, p, clk
}

func hasHelper(m *Manager) func() bool { return func() bool { return m.Helper() != nil } }
func noHelper(m *Manager) func() bool  { return func() bool { return m.Helper() == nil } }

func TestLaunchesHelperForConsoleUser(t *testing.T) {
	m, p, _ := start(t, true, nil)
	eventually(t, "yardımcı", hasHelper(m))
	h := m.Helper()
	if h.SessionID() != 1 || h.UserName() != "İsmail" {
		t.Errorf("oturum=%d kullanıcı=%q", h.SessionID(), h.UserName())
	}
	if pr := p.proc(0); pr.session != 1 || !strings.HasPrefix(pr.args[1], `\\.\pipe\rcontrol-session-`) {
		t.Errorf("başlatma = %+v", pr)
	}
	res, err := h.Call(context.Background(), "session.info", nil)
	if err != nil || string(res) != `{"method":"session.info"}` {
		t.Errorf("Call = %s, %v", res, err)
	}
	select {
	case <-m.Changes():
	case <-time.After(2 * time.Second):
		t.Error("Changes bildirimi yok")
	}
}

func TestNoHelperWithoutUser(t *testing.T) {
	m, p, clk := start(t, false, nil)
	clk.waitFor(t, t0.Add(PollInterval))
	if p.launches() != 0 || m.Helper() != nil {
		t.Errorf("başlatma = %d", p.launches())
	}
}

func TestLogoffStopsHelperAndNotifies(t *testing.T) {
	m, p, _ := start(t, true, nil)
	eventually(t, "yardımcı", hasHelper(m))
	<-m.Changes()
	p.set(0, false)
	m.Notify()
	eventually(t, "yardımcı gitti", noHelper(m))
	if !p.proc(0).wasKilled() {
		t.Error("yardımcı süreci sonlandırılmadı")
	}
	select {
	case <-m.Changes():
	case <-time.After(2 * time.Second):
		t.Error("Changes bildirimi yok")
	}
}

func TestPollDetectsLogoffWithoutNotify(t *testing.T) {
	m, p, clk := start(t, true, nil)
	eventually(t, "yardımcı", hasHelper(m))
	p.set(0, false)
	clk.waitFor(t, t0.Add(PollInterval))
	clk.Advance(PollInterval)
	eventually(t, "yoklama ile yardımcı gitti", noHelper(m))
}

func TestCrashRestartsWithBackoff(t *testing.T) {
	m, p, clk := start(t, true, nil)
	eventually(t, "yardımcı", hasHelper(m))
	for i, d := range []time.Duration{time.Second, 2 * time.Second, 4 * time.Second} {
		p.proc(i).crash()
		eventually(t, "çöküş fark edildi", noHelper(m))
		now := clk.Now()
		clk.waitFor(t, now.Add(d))
		clk.Advance(d - time.Millisecond)
		time.Sleep(30 * time.Millisecond)
		if p.launches() != i+1 {
			t.Fatalf("%d. çöküş: %v dolmadan yeniden başlatıldı", i+1, d)
		}
		clk.Advance(time.Millisecond)
		eventually(t, "yeniden başlatma", func() bool { return p.launches() == i+2 && m.Helper() != nil })
	}
}

func TestBackoffResetsAfterStableMinute(t *testing.T) {
	m, p, clk := start(t, true, nil)
	eventually(t, "yardımcı", hasHelper(m))
	p.proc(0).crash()
	eventually(t, "çöküş", noHelper(m))
	clk.waitFor(t, clk.Now().Add(time.Second))
	clk.Advance(time.Second)
	eventually(t, "ikinci başlatma", func() bool { return p.launches() == 2 && m.Helper() != nil })
	clk.Advance(StableAfter + time.Second)
	p.proc(1).crash()
	eventually(t, "çöküş", noHelper(m))
	clk.waitFor(t, clk.Now().Add(time.Second)) // 2 sn değil: sıfırlandı
}

func TestSessionSwitchReplacesHelper(t *testing.T) {
	m, p, _ := start(t, true, nil)
	eventually(t, "yardımcı", hasHelper(m))
	p.set(2, true)
	m.Notify()
	eventually(t, "oturum 2 yardımcısı", func() bool { h := m.Helper(); return h != nil && h.SessionID() == 2 })
	if !p.proc(0).wasKilled() || p.proc(1).session != 2 {
		t.Error("eski yardımcı sonlandırılmadı veya yenisi yanlış oturumda")
	}
}

func TestCallDuringLogoffFailsFast(t *testing.T) {
	release := make(chan struct{})
	defer close(release)
	m, p, _ := start(t, true, func(ctx context.Context, method string, _ json.RawMessage) (any, *protocol.Error) {
		select {
		case <-release:
		case <-ctx.Done():
		}
		return struct{}{}, nil
	})
	eventually(t, "yardımcı", hasHelper(m))
	h := m.Helper()
	errc := make(chan error, 1)
	go func() {
		_, err := h.Call(context.Background(), "session.lock", nil)
		errc <- err
	}()
	time.Sleep(50 * time.Millisecond)
	p.set(0, false)
	m.Notify()
	select {
	case err := <-errc:
		if err == nil {
			t.Error("hata bekleniyordu")
		}
	case <-time.After(2 * time.Second):
		t.Fatal("çağrı asılı kaldı")
	}
}
