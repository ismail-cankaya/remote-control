//go:build windows

// Package session, etkin konsol oturumunu izler ve o oturumda rc-session
// yardımcısını başlatır, yeniden başlatır ve durdurur (ADR-0020).
package session

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
)

const (
	// PollInterval, oturum olaylarına ek güvence olarak yoklama aralığıdır.
	PollInterval = 5 * time.Second
	// StableAfter, bu kadar ayakta kalan yardımcının çöküşü geri çekilmeyi sıfırlar.
	StableAfter = time.Minute
	// AcceptTimeout, başlatılan yardımcının boruya bağlanması için süredir.
	AcceptTimeout = 10 * time.Second
)

// backoff, art arda çöküşlerde yeniden başlatma gecikmeleridir.
var backoff = []time.Duration{time.Second, 2 * time.Second, 4 * time.Second, 8 * time.Second, 16 * time.Second, 30 * time.Second}

// Platform, oturum sorgusu ve yardımcı başlatmanın işletim sistemi katmanıdır.
type Platform interface {
	ConsoleSession() (id uint32, user *windows.SID, userName string, ok bool)
	Launch(sessionID uint32, exe string, args []string) (Process, error)
}

// Process, başlatılmış bir yardımcı sürecidir.
type Process interface {
	PID() uint32
	Wait() error
	Kill() error
}

// Clock, testlerde sahtesi kullanılan saattir.
type Clock interface {
	Now() time.Time
	After(d time.Duration) <-chan time.Time
}

type realClock struct{}

func (realClock) Now() time.Time                         { return time.Now() }
func (realClock) After(d time.Duration) <-chan time.Time { return time.After(d) }

// Helper, bağlı bir yardımcıdır.
type Helper interface {
	Call(ctx context.Context, method string, params any) (json.RawMessage, error)
	SessionID() uint32
	UserName() string
}

type running struct {
	sessionID uint32
	user      *windows.SID
	userName  string
	proc      Process
	conn      *ipc.Conn
	started   time.Time
	exited    chan struct{}
}

func (r *running) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	return r.conn.Call(ctx, method, params)
}
func (r *running) SessionID() uint32 { return r.sessionID }
func (r *running) UserName() string  { return r.userName }

// Manager, konsol oturumundaki tek yardımcıyı yönetir.
type Manager struct {
	p     Platform
	exe   string
	log   *slog.Logger
	clock Clock

	notify  chan struct{}
	changes chan struct{}

	mu  sync.Mutex
	cur *running

	// yalnız Run goroutine'i
	attempt   int
	nextStart time.Time
}

// NewManager oluşturur; clock nil ise gerçek saat.
func NewManager(p Platform, helperExe string, log *slog.Logger, clock Clock) *Manager {
	if clock == nil {
		clock = realClock{}
	}
	return &Manager{
		p: p, exe: helperExe, log: log, clock: clock,
		notify:  make(chan struct{}, 1),
		changes: make(chan struct{}, 1),
	}
}

// Notify, oturum değişikliği olduğunu bildirir (SERVICE_CONTROL_SESSIONCHANGE).
func (m *Manager) Notify() {
	select {
	case m.notify <- struct{}{}:
	default:
	}
}

// Changes, yardımcı gelip gidince sinyal verir (tek tüketici).
func (m *Manager) Changes() <-chan struct{} { return m.changes }

// Helper bağlı yardımcıyı döndürür; yoksa nil.
func (m *Manager) Helper() Helper {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.cur == nil {
		return nil
	}
	return m.cur
}

func (m *Manager) signal() {
	select {
	case m.changes <- struct{}{}:
	default:
	}
}

// Run ctx bitene kadar yardımcıyı konsol oturumuyla uzlaştırır.
func (m *Manager) Run(ctx context.Context) {
	defer m.stop("servis duruyor")
	for {
		m.reconcile(ctx)
		wait := PollInterval
		if !m.nextStart.IsZero() {
			if d := m.nextStart.Sub(m.clock.Now()); d < wait {
				wait = max(d, 0)
			}
		}
		var exited chan struct{}
		m.mu.Lock()
		if m.cur != nil {
			exited = m.cur.exited
		}
		m.mu.Unlock()
		select {
		case <-ctx.Done():
			return
		case <-m.notify:
		case <-m.clock.After(wait):
		case <-exited:
			m.crashed()
		}
	}
}

func (m *Manager) reconcile(ctx context.Context) {
	id, user, name, ok := m.p.ConsoleSession()
	m.mu.Lock()
	cur := m.cur
	m.mu.Unlock()
	if cur != nil {
		if ok && cur.sessionID == id && cur.user.Equals(user) {
			return
		}
		m.stop("konsol oturumu değişti")
		m.attempt, m.nextStart = 0, time.Time{}
	}
	if !ok {
		return
	}
	if !m.nextStart.IsZero() && m.clock.Now().Before(m.nextStart) {
		return
	}
	m.nextStart = time.Time{}
	if err := m.start(ctx, id, user, name); err != nil {
		m.log.Error("oturum yardımcısı başlatılamadı", "session", id, "err", err)
		m.scheduleRetry(false)
	}
}

func (m *Manager) start(ctx context.Context, id uint32, user *windows.SID, name string) error {
	pipe := ipc.RandomName()
	l, err := ipc.Listen(pipe, user)
	if err != nil {
		return err
	}
	defer l.Close()
	proc, err := m.p.Launch(id, m.exe, []string{"--pipe", pipe, "--lang", lang.Code()})
	if err != nil {
		return err
	}
	actx, cancel := context.WithTimeout(ctx, AcceptTimeout)
	defer cancel()
	conn, err := l.Accept(actx, proc.PID())
	if err != nil {
		proc.Kill()
		return err
	}
	r := &running{sessionID: id, user: user, userName: name, proc: proc, conn: conn, started: m.clock.Now(), exited: make(chan struct{})}
	var once sync.Once
	exit := func() { once.Do(func() { close(r.exited) }) }
	go func() { proc.Wait(); exit() }()
	go func() { <-conn.Done(); exit() }()
	m.mu.Lock()
	m.cur = r
	m.mu.Unlock()
	m.log.Info("oturum yardımcısı bağlandı", "session", id, "user", name, "pid", proc.PID())
	m.signal()
	return nil
}

// crashed, istenmeden kapanan yardımcıyı temizler ve yeniden başlatmayı zamanlar.
func (m *Manager) crashed() {
	m.mu.Lock()
	cur := m.cur
	m.mu.Unlock()
	if cur == nil {
		return
	}
	stable := m.clock.Now().Sub(cur.started) >= StableAfter
	m.stop("oturum yardımcısı kapandı")
	m.scheduleRetry(stable)
}

func (m *Manager) scheduleRetry(reset bool) {
	if reset {
		m.attempt = 0
	}
	d := backoff[min(m.attempt, len(backoff)-1)]
	m.attempt++
	m.nextStart = m.clock.Now().Add(d)
	m.log.Info("oturum yardımcısı yeniden başlatılacak", "after", d)
}

func (m *Manager) stop(reason string) {
	m.mu.Lock()
	cur := m.cur
	m.cur = nil
	m.mu.Unlock()
	if cur == nil {
		return
	}
	cur.conn.Close()
	cur.proc.Kill()
	m.log.Info("oturum yardımcısı durduruldu", "session", cur.sessionID, "reason", reason)
	m.signal()
}
