package power

import (
	"errors"
	"sync"
	"testing"
	"time"
)

type shutdownCall struct {
	restart bool
	delay   time.Duration
	force   bool
	message string
}

type fakeOS struct {
	mu        sync.Mutex
	shutdowns []shutdownCall
	aborts    int
	abortErr  error
	suspends  []bool
	logoffs   []uint32
	hibernate bool
	failNext  error
}

func (f *fakeOS) Shutdown(restart bool, delay time.Duration, force bool, message string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.failNext != nil {
		err := f.failNext
		f.failNext = nil
		return err
	}
	f.shutdowns = append(f.shutdowns, shutdownCall{restart, delay, force, message})
	return nil
}

func (f *fakeOS) Abort() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.aborts++
	return f.abortErr
}

func (f *fakeOS) Suspend(hibernate bool) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.suspends = append(f.suspends, hibernate)
	return nil
}

func (f *fakeOS) Logoff(sessionID uint32, force bool) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.logoffs = append(f.logoffs, sessionID)
	return nil
}

func (f *fakeOS) HibernateAvailable() bool { return f.hibernate }

type fakeClock struct {
	now     time.Time
	delays  []time.Duration
	pending []func()
}

func (c *fakeClock) Now() time.Time { return c.now }
func (c *fakeClock) After(d time.Duration, fn func()) {
	c.delays = append(c.delays, d)
	c.pending = append(c.pending, fn)
}
func (c *fakeClock) fire() {
	fns := c.pending
	c.pending = nil
	for _, fn := range fns {
		fn()
	}
}

var t0 = time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)

func newTest() (*Controller, *fakeOS, *fakeClock) {
	os := &fakeOS{hibernate: true}
	clk := &fakeClock{now: t0}
	return NewController(os, clk.Now, clk.After), os, clk
}

func TestScheduleRecordsPendingAndMessage(t *testing.T) {
	c, os, _ := newTest()
	at, err := c.Schedule(ActionShutdown, 30*time.Second, false, "Telefon")
	if err != nil {
		t.Fatal(err)
	}
	if !at.Equal(t0.Add(30 * time.Second)) {
		t.Errorf("at = %v", at)
	}
	want := shutdownCall{false, 30 * time.Second, false, "Uzaktan Kontrol: Telefon tarafından kapatma istendi"}
	if len(os.shutdowns) != 1 || os.shutdowns[0] != want {
		t.Fatalf("shutdowns = %+v", os.shutdowns)
	}
	p := c.State()
	if p == nil || p.Action != ActionShutdown || !p.At.Equal(at) {
		t.Fatalf("state = %+v", p)
	}
	if _, err := c.Schedule(ActionRestart, 0, false, "Telefon"); err != nil {
		t.Fatal(err)
	}
	if got := os.shutdowns[1]; !got.restart || got.message != "Uzaktan Kontrol: Telefon tarafından yeniden başlatma istendi" {
		t.Errorf("restart call = %+v", got)
	}
}

func TestDelayOutOfRange(t *testing.T) {
	c, os, _ := newTest()
	for _, d := range []time.Duration{-time.Second, 601 * time.Second} {
		if _, err := c.Schedule(ActionShutdown, d, false, "x"); !errors.Is(err, ErrInvalidDelay) {
			t.Errorf("delay %v: err = %v", d, err)
		}
	}
	if _, err := c.Schedule(ActionShutdown, 600*time.Second, false, "x"); err != nil {
		t.Errorf("600 sn kabul edilmeli: %v", err)
	}
	if _, err := c.Schedule("explode", time.Second, false, "x"); !errors.Is(err, ErrInvalidAction) {
		t.Errorf("unknown action err = %v", err)
	}
	if len(os.shutdowns) != 1 {
		t.Errorf("shutdowns = %d", len(os.shutdowns))
	}
}

func TestSecondScheduleReplacesPending(t *testing.T) {
	c, os, _ := newTest()
	c.Schedule(ActionShutdown, 300*time.Second, false, "x")
	c.Schedule(ActionRestart, 60*time.Second, false, "x")
	if os.aborts != 1 {
		t.Errorf("aborts = %d, want 1", os.aborts)
	}
	if p := c.State(); p == nil || p.Action != ActionRestart {
		t.Errorf("state = %+v", p)
	}
}

func TestReplaceIgnoresNoPendingFromOS(t *testing.T) {
	c, os, _ := newTest()
	c.Schedule(ActionShutdown, 300*time.Second, false, "x")
	os.abortErr = ErrNoPending // kullanıcı PC'de iptal etmiş
	if _, err := c.Schedule(ActionRestart, 60*time.Second, false, "x"); err != nil {
		t.Fatalf("err = %v", err)
	}
}

func TestCancelWithoutPending(t *testing.T) {
	c, os, _ := newTest()
	ok, err := c.Cancel()
	if err != nil || ok {
		t.Errorf("Cancel = %v, %v", ok, err)
	}
	if os.aborts != 0 {
		t.Errorf("aborts = %d", os.aborts)
	}
}

func TestCancelPending(t *testing.T) {
	c, os, _ := newTest()
	c.Schedule(ActionRestart, 30*time.Second, false, "x")
	ok, err := c.Cancel()
	if err != nil || !ok || os.aborts != 1 || c.State() != nil {
		t.Errorf("Cancel = %v, %v; aborts %d; state %+v", ok, err, os.aborts, c.State())
	}
}

func TestCancelWhenOSHasNoShutdown(t *testing.T) {
	c, os, _ := newTest()
	c.Schedule(ActionRestart, 30*time.Second, false, "x")
	os.abortErr = ErrNoPending
	ok, err := c.Cancel()
	if err != nil || ok || c.State() != nil {
		t.Errorf("Cancel = %v, %v; state %+v", ok, err, c.State())
	}
}

func TestPendingClearsAfterDeadline(t *testing.T) {
	c, os, clk := newTest()
	c.Schedule(ActionShutdown, 30*time.Second, false, "x")
	clk.now = t0.Add(31 * time.Second)
	if p := c.State(); p != nil {
		t.Errorf("state = %+v", p)
	}
	if ok, _ := c.Cancel(); ok || os.aborts != 0 {
		t.Errorf("geçmiş kapatma iptal edilmemeli")
	}
}

func TestShutdownFailureLeavesNoPending(t *testing.T) {
	c, os, _ := newTest()
	os.failNext = errors.New("access denied")
	if _, err := c.Schedule(ActionShutdown, 30*time.Second, false, "x"); err == nil {
		t.Fatal("hata bekleniyordu")
	}
	if c.State() != nil {
		t.Error("başarısız kapatma bekleyen sayılmamalı")
	}
}

func TestSuspendRunsAfterOneSecond(t *testing.T) {
	c, os, clk := newTest()
	if err := c.Suspend(false); err != nil {
		t.Fatal(err)
	}
	if len(os.suspends) != 0 {
		t.Fatal("uyku hemen çağrılmamalı")
	}
	if len(clk.delays) != 1 || clk.delays[0] != time.Second {
		t.Fatalf("delays = %v", clk.delays)
	}
	clk.fire()
	if len(os.suspends) != 1 || os.suspends[0] {
		t.Errorf("suspends = %v", os.suspends)
	}
}

func TestHibernateUnavailable(t *testing.T) {
	c, os, clk := newTest()
	os.hibernate = false
	if err := c.Suspend(true); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("err = %v", err)
	}
	if len(clk.delays) != 0 {
		t.Error("zamanlanmamalı")
	}
	if c.HibernateAvailable() {
		t.Error("HibernateAvailable = true")
	}
}

func TestForceFlagPassedThrough(t *testing.T) {
	c, os, _ := newTest()
	c.Schedule(ActionRestart, 0, true, "x")
	if !os.shutdowns[0].force {
		t.Error("force iletilmedi")
	}
}

func TestLogoffPassesSession(t *testing.T) {
	c, os, _ := newTest()
	if err := c.Logoff(3, true); err != nil || len(os.logoffs) != 1 || os.logoffs[0] != 3 {
		t.Errorf("logoff = %v %v", err, os.logoffs)
	}
}
